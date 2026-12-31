locals {
  native_bazel_workload = {
    kind     = "bazel"
    workflow = ".github/workflows/main.yaml"
    platform = "linux_amd64"
    key      = "ci-workload"
    queue    = buildkite_cluster_queue.hosted.key
  }

  pipeline_workloads = {
    action_router = [merge(local.native_bazel_workload, {
      platform = "linux_x86_64_musl"
    })]
    autoscaler = [merge(local.native_bazel_workload, {
      workflow = ".github/workflows/master.yaml"
    })]
    browser = [local.native_bazel_workload]
    clientd = [local.native_bazel_workload]
    deployments = [merge(local.native_bazel_workload, {
      queue = buildkite_cluster_queue.hosted_memory.key
    })]
    portal = [
      merge(local.native_bazel_workload, {
        workflow = ".github/workflows/backend.yaml"
        key      = "portal-backend"
        queue    = buildkite_cluster_queue.hosted_memory.key
      }),
      {
        kind     = "node"
        workflow = ".github/workflows/frontend.yaml"
        key      = "portal-frontend"
        queue    = buildkite_cluster_queue.hosted.key
      }
    ]
    remote_asset     = [local.native_bazel_workload]
    remote_execution = [local.native_bazel_workload]
    storage = [merge(local.native_bazel_workload, {
      # The filesystem tests need consistent device IDs for files and directories.
      test_tmp_root = "/dev/shm"
    })]
  }

  pipeline_steps = {
    for name, workloads in local.pipeline_workloads : name => templatefile("${path.module}/pipelines/workflow.yml", {
      # Escape shell dollars for Buildkite interpolation in the static steps.
      advance_ci_ref      = indent(6, replace(chomp(file("${path.module}/pipelines/advance-ci-ref.sh")), "$", "$$"))
      workflow_translator = indent(6, replace(chomp(file("${path.module}/pipelines/translate-workflow.py")), "$", "$$"))
      queue               = buildkite_cluster_queue.hosted.key
      workloads_base64    = base64encode(jsonencode(workloads))
      bazel_setup_base64  = filebase64("${path.module}/pipelines/setup-bazel.sh")
      bazel_bep_file      = ".buildkite-bazel-events.pb"
      bazel_annotate      = "bazel-annotate#v1.1.1"
    })
  }
}

data "buildkite_cluster" "default" {
  name = "Default cluster"
}

moved {
  from = buildkite_pipeline.action_router_shadow
  to   = buildkite_pipeline.action_router
}

moved {
  from = buildkite_pipeline_webhook.action_router_shadow
  to   = buildkite_pipeline_webhook.action_router
}

resource "buildkite_cluster_queue" "hosted" {
  cluster_id  = data.buildkite_cluster.default.id
  key         = "bb-hosted"
  description = "Buildkite-hosted Linux AMD64 agents for Buildbarn CI"

  hosted_agents = {
    instance_shape = "LINUX_AMD64_2X4"
  }
}

resource "buildkite_cluster_queue" "hosted_memory" {
  cluster_id  = data.buildkite_cluster.default.id
  key         = "bb-hosted-memory"
  description = "Buildkite-hosted Linux AMD64 agents for memory-intensive builds"

  hosted_agents = {
    instance_shape = "LINUX_AMD64_4X16"
  }
}

# Forget the old resources without interrupting jobs already queued on bb-local.
removed {
  from = buildkite_cluster_queue.local
}

removed {
  from = buildkite_cluster_agent_token.local
}

resource "buildkite_pipeline" "action_router" {
  name                 = "bb-action-router"
  visibility           = "PUBLIC"
  emoji                = ":traffic_light:"
  color                = "#4f46e5"
  slug                 = "bb-action-router"
  repository           = "https://github.com/buildbarn/bb-action-router.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.action_router

  # Run only on pushes to main; do not run pull request builds.
  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  # This is an evaluation pipeline; newer main commits replace queued work.
  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "action_router" {
  pipeline_id = buildkite_pipeline.action_router.id
  repository  = buildkite_pipeline.action_router.repository
}

resource "buildkite_pipeline" "autoscaler" {
  name                 = "bb-autoscaler"
  visibility           = "PUBLIC"
  emoji                = ":chart_with_upwards_trend:"
  color                = "#f97316"
  slug                 = "bb-autoscaler"
  repository           = "https://github.com/buildbarn/bb-autoscaler.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.autoscaler

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "autoscaler" {
  pipeline_id = buildkite_pipeline.autoscaler.id
  repository  = buildkite_pipeline.autoscaler.repository
}

resource "buildkite_pipeline" "browser" {
  name                 = "bb-browser"
  visibility           = "PUBLIC"
  emoji                = ":mag:"
  color                = "#16a34a"
  slug                 = "bb-browser"
  repository           = "https://github.com/buildbarn/bb-browser.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.browser

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "browser" {
  pipeline_id = buildkite_pipeline.browser.id
  repository  = buildkite_pipeline.browser.repository
}

resource "buildkite_pipeline" "clientd" {
  name                 = "bb-clientd"
  visibility           = "PUBLIC"
  emoji                = ":satellite:"
  color                = "#16a34a"
  slug                 = "bb-clientd"
  repository           = "https://github.com/buildbarn/bb-clientd.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.clientd

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "clientd" {
  pipeline_id = buildkite_pipeline.clientd.id
  repository  = buildkite_pipeline.clientd.repository
}

resource "buildkite_pipeline" "deployments" {
  name                 = "bb-deployments"
  visibility           = "PUBLIC"
  emoji                = ":rocket:"
  color                = "#8b5cf6"
  slug                 = "bb-deployments"
  repository           = "https://github.com/buildbarn/bb-deployments.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.deployments

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "deployments" {
  pipeline_id = buildkite_pipeline.deployments.id
  repository  = buildkite_pipeline.deployments.repository
}

resource "buildkite_pipeline" "portal" {
  name                 = "bb-portal"
  visibility           = "PUBLIC"
  emoji                = ":door:"
  color                = "#ec4899"
  slug                 = "bb-portal"
  repository           = "https://github.com/buildbarn/bb-portal.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.portal

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "portal" {
  pipeline_id = buildkite_pipeline.portal.id
  repository  = buildkite_pipeline.portal.repository
}

resource "buildkite_pipeline" "remote_asset" {
  name                 = "bb-remote-asset"
  visibility           = "PUBLIC"
  emoji                = ":package:"
  color                = "#0891b2"
  slug                 = "bb-remote-asset"
  repository           = "https://github.com/buildbarn/bb-remote-asset.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.remote_asset

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "remote_asset" {
  pipeline_id = buildkite_pipeline.remote_asset.id
  repository  = buildkite_pipeline.remote_asset.repository
}

resource "buildkite_pipeline" "remote_execution" {
  name                 = "bb-remote-execution"
  visibility           = "PUBLIC"
  emoji                = ":hammer_and_wrench:"
  color                = "#0f766e"
  slug                 = "bb-remote-execution"
  repository           = "https://github.com/buildbarn/bb-remote-execution.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.remote_execution

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "remote_execution" {
  pipeline_id = buildkite_pipeline.remote_execution.id
  repository  = buildkite_pipeline.remote_execution.repository
}

resource "buildkite_pipeline" "storage" {
  name                 = "bb-storage"
  visibility           = "PUBLIC"
  emoji                = ":floppy_disk:"
  color                = "#a16207"
  slug                 = "bb-storage"
  repository           = "https://github.com/buildbarn/bb-storage.git"
  cluster_id           = data.buildkite_cluster.default.id
  default_branch       = "main"
  branch_configuration = "main"
  steps                = local.pipeline_steps.storage

  provider_settings = {
    trigger_mode          = "code"
    build_branches        = true
    build_pull_requests   = false
    publish_commit_status = true
  }

  cancel_intermediate_builds = true
}

resource "buildkite_pipeline_webhook" "storage" {
  pipeline_id = buildkite_pipeline.storage.id
  repository  = buildkite_pipeline.storage.repository
}
