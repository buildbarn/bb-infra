"""Translate native CI workloads from Buildbarn's generated GitHub workflows."""

import argparse
import base64
from itertools import groupby
import json
from pathlib import Path
import re
import shlex


# Match a literal dollar without a backslash escape, which Buildkite interprets
# when it interpolates the static command containing this script.
EXPRESSION = re.compile(r"[$]\{\{\s*(.*?)\s*\}\}")
BAZEL_STEP = re.compile(r"^bazel[ \t]+(?:build\b|test\b|[$]\{\{)")


def terms(tokens, operator):
    for is_operator, group in groupby(tokens, lambda token: token == operator):
        if not is_operator:
            yield list(group)


def expression_value(token, host):
    if token.startswith("matrix.host."):
        return host[token.removeprefix("matrix.host.")]
    if len(token) >= 2 and token.startswith("'") and token.endswith("'"):
        return token[1:-1]
    raise ValueError(f"Unsupported workflow expression value: {token}")


def evaluate(expression, host):
    lexer = shlex.shlex(expression, posix=False, punctuation_chars="&|=!")
    lexer.whitespace_split = True
    lexer.commenters = ""
    tokens = list(lexer)
    operators = {"&&", "||"}
    if (
        not tokens
        or tokens[0] in operators
        or tokens[-1] in operators
        or any(left in operators and right in operators for left, right in zip(tokens, tokens[1:]))
    ):
        raise ValueError(f"Invalid workflow expression: {expression}")

    value = False
    for alternatives in terms(tokens, "||"):
        for term in terms(alternatives, "&&"):
            if len(term) == 1:
                value = expression_value(term[0], host)
            elif len(term) == 3 and term[1] in {"==", "!="}:
                same = expression_value(term[0], host) == expression_value(term[2], host)
                value = same if term[1] == "==" else not same
            else:
                raise ValueError(f"Unsupported workflow expression: {expression}")
            if not value:
                break
        if value:
            break
    return value


def native_commands(workflow, platform):
    job = workflow["jobs"]["build_and_test"]
    hosts = [
        host
        for host in job["strategy"]["matrix"]["host"]
        if host["platform_name"] == platform and host["bazel_os"] == "linux"
    ]
    if len(hosts) != 1:
        raise ValueError(f"Expected one Linux matrix entry for {platform}, found {len(hosts)}")
    host = hosts[0] | {"cross_compile": False, "lint": False, "upload": False}

    commands = []
    for step in job["steps"]:
        script = step.get("run", "").strip()
        if not BAZEL_STEP.match(script):
            continue
        condition = step.get("if")
        if condition:
            condition = condition.removeprefix("${{").removesuffix("}}").strip()
        if condition and not evaluate(condition, host):
            continue
        extra = step.keys() - {"name", "if", "run", "shell"}
        if extra or step.get("shell", "bash") != "bash":
            raise ValueError(f"Unsupported settings for Bazel step {step.get('name')}: {sorted(extra)}")
        script = EXPRESSION.sub(lambda match: str(evaluate(match[1], host)), script)
        match = re.match(r"^bazel[ \t]+(build|test)\b", script)
        if not match or "${{" in script:
            raise ValueError(f"Expected a native Bazel build or test command: {script}")
        commands.append((match[1], script[match.end():]))
    if not any(operation == "test" for operation, _ in commands):
        raise ValueError(f"No native Bazel test command found for {platform}")
    return commands


def bazel_step(workload, workflow, setup, plugin, bep_file):
    command_lines = ["set -euo pipefail", setup.rstrip()]
    test_tmp_root = workload.get("test_tmp_root")
    if test_tmp_root:
        tmp_template = shlex.quote(f"{test_tmp_root}/bb-tests.XXXXXXXX")
        # Bazel's sandbox rewrites TMPDIR. Set it when launching the test.
        command_lines.extend([
            f'test_tmp="$(runuser --user buildbarn -- mktemp -d {tmp_template})"',
            'trap \'rm -rf -- "$test_tmp"\' EXIT',
        ])
    event_flag = shlex.quote(f"--build_event_binary_file={bep_file}")
    for operation, args in native_commands(workflow, workload["platform"]):
        if "--build_event_binary_file" in args:
            raise ValueError("The Buildkite wrapper owns --build_event_binary_file")
        test_flag = ""
        if operation == "test" and test_tmp_root:
            if "--run_under" in args:
                raise ValueError("The tmpfs workload already sets --run_under")
            test_flag = ' --run_under="/usr/bin/env TMPDIR=$test_tmp"'
        # Preserve events on failure, and clear the previous file before the next invocation.
        command_lines.extend([
            f"rm -f -- {shlex.quote(bep_file)}",
            f"bazel {operation} {event_flag}{test_flag}{args}",
        ])
    return {
        "label": ":bazel: build and test",
        "key": workload["key"],
        "agents": {"queue": workload["queue"]},
        "plugins": [{plugin: {"bep_file": bep_file, "skip_if_no_bep": True}}],
        "command": "\n".join(command_lines) + "\n",
    }


def node_step(workload, workflow):
    command_lines = ["set -euo pipefail"]
    has_setup = False
    has_commands = False
    for step in workflow["jobs"]["build_and_test"]["steps"]:
        uses = step.get("uses", "")
        extra = step.keys() - {"name", "uses", "with", "run", "working-directory", "shell"}
        if extra or step.get("shell", "bash") != "bash":
            raise ValueError(f"Unsupported settings for Node step {step.get('name')}: {sorted(extra)}")
        if uses.startswith("actions/checkout@") and not step.get("with"):
            continue
        if uses.startswith("actions/setup-node@"):
            options = step.get("with", {})
            if options.keys() != {"node-version-file"} or has_setup:
                raise ValueError("Expected one setup-node step with node-version-file")
            version_file = shlex.quote(options["node-version-file"])
            command_lines.extend([
                f'node_version="$(cat -- {version_file})"',
                'node_version="${node_version#v}"',
                r'[[ "$node_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]',
                'curl --fail --location "https://nodejs.org/dist/v${node_version}/node-v${node_version}-linux-x64.tar.xz"'
                ' | tar -xJ --strip-components=1 -C "$HOME"',
                'export PATH="$HOME/bin:$PATH"',
            ])
            has_setup = True
            continue
        if uses or "with" in step:
            raise ValueError(f"Unsupported Node workflow action: {uses}")
        script = step["run"]
        directory = step.get("working-directory")
        if "${{" in script or (directory and "${{" in directory):
            raise ValueError(f"Unsupported expression in Node step {step.get('name')}")
        if directory:
            script = f"(\ncd -- {shlex.quote(directory)}\n{script.rstrip()}\n)"
        command_lines.append(script.rstrip())
        has_commands = True
    if not has_setup or not has_commands:
        raise ValueError("Expected a Node setup step and frontend commands")
    return {
        "label": ":node: build and test",
        "key": workload["key"],
        "agents": {"queue": workload["queue"]},
        "command": "\n".join(command_lines) + "\n",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workloads-base64", required=True)
    parser.add_argument("--plugin", required=True)
    parser.add_argument("--bep-file", required=True)
    parser.add_argument("--setup-base64", required=True)
    args = parser.parse_args()
    try:
        workloads = json.loads(base64.b64decode(args.workloads_base64, validate=True))
        if not workloads:
            raise ValueError("Expected at least one workload")
        setup = base64.b64decode(args.setup_base64, validate=True).decode()
        steps = []
        for workload in workloads:
            path = Path(workload["workflow"])
            workflow = json.loads(path.read_text())
            if workload["kind"] == "bazel":
                step = bazel_step(workload, workflow, setup, args.plugin, args.bep_file)
            elif workload["kind"] == "node":
                step = node_step(workload, workflow)
            else:
                raise ValueError(f"Unsupported workload kind: {workload['kind']}")
            steps.append(step)
        print(json.dumps({"steps": steps}))
    except (OSError, KeyError, TypeError, ValueError) as error:
        parser.exit(1, f"Cannot translate repository workflow: {error}\n")


if __name__ == "__main__":
    main()
