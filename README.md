# Buildbarn dev infrastructure

This OpenTofu root manages Buildkite pipelines for the `bb-*` repositories with
GitHub Actions CI. The pipelines run on pushes to `main`. GitHub Actions remains
the required check and is the only system that publishes artifacts or
containers during this evaluation.

## Requirements

- OpenTofu 1.8 or newer
- A Buildkite API token for the `buildbarn` organization with `read_pipelines`
  and `write_pipelines` scopes
- GitHub App integrations connected to the repositories managed here; the
  pipeline webhook resources use those integrations

The API token is read from `BUILDKITE_API_TOKEN`. Do not put it in a tfvars file
or commit it. This organization has Teams disabled, so the pipeline is created
without a team assignment; Buildkite gives all organization members access.

OpenTofu creates a dedicated self-hosted queue, `bb-local`, and a cluster agent
token. The token is a sensitive output and is stored in local OpenTofu state;
keep that state file private. On this computer, start one agent with the
`queue=bb-local` tag to run these pipelines.

## Initialize and review

The state backend is intentionally not selected here because its storage and
credentials must match the existing Buildbarn infrastructure. Configure a
shared, encrypted backend before multiple operators or automation apply this
root. Until then, keep any local state file private and untracked.

```sh
cd bb-infra
tofu init
tofu fmt -check
tofu validate
tofu plan
```

Applying creates pipelines under `https://buildkite.com/buildbarn/` for
`bb-action-router`, `bb-autoscaler`, `bb-clientd`, `bb-deployments`, `bb-portal`,
`bb-remote-asset`, `bb-remote-execution`, and `bb-storage`. Each pipeline is
limited to `main` and installs a GitHub webhook. Bazel pipelines use the
repository's `.bazelversion` and run Linux build and test commands; the Portal
pipeline also runs its frontend checks. The local agent pipelines share Bazel
downloads through `/home/alexeagle/.cache/bazel/_bazel_alexeagle/cache/repos/v1`
and run `bazel clean --expunge` on exit to remove per-workspace output bases
while preserving the repository cache. Each pipeline has a final ref-update step
that advances `refs/ci/last-known-green` only after its workload steps pass. The
step reads the optional `changes_github_app_id` and
`changes_github_app_private_key` Buildkite cluster secrets. It mints a short-lived
GitHub App installation token scoped to the current repository and Contents
write, then creates or fast-forwards the ref without force. Without those secrets
it skips the update. The Changes.sh app must be installed on the repositories
and have Contents write permission.

These pipelines do not publish binaries, create release tags, push containers,
or participate in GitHub branch protection.
