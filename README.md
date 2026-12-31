# Buildbarn dev infrastructure

This OpenTofu root manages Buildkite pipelines for the `bb-*` repositories with
GitHub Actions CI. The pipelines run on pushes to `main`. GitHub Actions remains
the required check and is the only system that publishes artifacts or
containers during this evaluation.

## Requirements

- OpenTofu 1.8 or newer
- A Buildkite API token for the `buildbarn` organization with `read_pipelines`,
  `write_pipelines`, `read_clusters`, and `write_clusters` scopes
- Buildkite-hosted Linux AMD64 capacity in the organization
- GitHub App integrations connected to the repositories managed here; the
  pipeline webhook resources use those integrations

The API token is read from `BUILDKITE_API_TOKEN`. Do not put it in a tfvars file
or commit it. This organization has Teams disabled, so the pipeline is created
without a team assignment; Buildkite gives all organization members access.

OpenTofu creates two Linux AMD64 queues in the Default cluster. Most steps run
on `bb-hosted` with 2 vCPUs and 4 GB of RAM. The Portal backend and Deployments
workloads compile the generated Portal Ent package on `bb-hosted-memory`
with 4 vCPUs and 16 GB of RAM.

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
`bb-action-router`, `bb-autoscaler`, `bb-browser`, `bb-clientd`, `bb-deployments`,
`bb-portal`, `bb-remote-asset`, `bb-remote-execution`, and `bb-storage`. Each pipeline is
limited to `main` and installs a GitHub webhook. Bazel jobs install Bazelisk,
which reads the repository's `.bazelversion`, and run build and test commands
as an unprivileged user. The Portal pipeline also runs its frontend checks.
Bazel steps emit build events for Buildkite's failure annotations. Storage
uses a tmpfs for test data because OverlayFS can report different device IDs
for a directory and its files.

Each Buildkite pipeline uploads its workload from the generated workflow in
the checked-out repo. The translator reads the native Linux Bazel build and
test commands from `build_and_test` in `.github/workflows/main.yaml`.
Autoscaler uses `master.yaml`, and Portal uses its separate `backend.yaml`
and `frontend.yaml` workflows.
OpenTofu controls the queues, annotations, and ref update, which waits for
the uploaded workloads to pass.

Each pipeline advances `refs/ci/last-known-green` after its workload steps
pass. The ref-update step reads the `changes_github_app_id` Buildkite cluster
secret and defaults to `5292389` when it is unset. It uses the
`changes_github_app_private_key` secret
to mint a short-lived GitHub App installation token scoped to the current
repository and Contents write, then creates or fast-forwards the ref without
force. Without the private key it skips the update. The Changes.sh app must be
installed on the repositories and have Contents write permission.

These pipelines do not publish binaries, create release tags, push containers,
or participate in GitHub branch protection.

## TODO — Generate Buildkite steps directly from Jsonnet

When the component repos are ready to change their workflow generators, define
the shared build and test workloads once in each repo's Jsonnet. Give GitHub
Actions and Buildkite separate renderers over those definitions.

- Keep generating the checked-in GitHub Actions workflows with the GitHub renderer.
- Add a Buildkite renderer that emits `{"steps": [...]}` as JSON. The Buildkite
  bootstrap should run it from the commit under test and pass its output to
  `buildkite-agent pipeline upload`.
- Keep queue routing, Bazel failure annotations, and the
  `refs/ci/last-known-green` gate in `bb-infra`. Verify that the gate waits for
  every uploaded workload before switching a repo to the new renderer.

Keep using the generated GitHub Actions workflows as input to the translator
until the component repos adopt the Buildkite renderer.
