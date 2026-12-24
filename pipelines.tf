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

resource "buildkite_cluster_queue" "local" {
  cluster_id  = data.buildkite_cluster.default.id
  key         = "bb-local"
  description = "Local self-hosted Linux agent for Buildbarn CI"

  dispatch_paused = false
}

resource "buildkite_cluster_agent_token" "local" {
  cluster_id  = data.buildkite_cluster.default.id
  description = "Buildbarn local development agent"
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
  steps                = file("${path.module}/pipelines/action-router.yml")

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
  steps                = file("${path.module}/pipelines/autoscaler.yml")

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
  steps                = file("${path.module}/pipelines/clientd.yml")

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
  steps                = file("${path.module}/pipelines/deployments.yml")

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
  steps                = file("${path.module}/pipelines/portal.yml")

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
  steps                = file("${path.module}/pipelines/remote-asset.yml")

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
  steps                = file("${path.module}/pipelines/remote-execution.yml")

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
  steps                = file("${path.module}/pipelines/storage.yml")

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
