output "action_router_pipeline_url" {
  description = "Buildkite pipeline created for bb-action-router."
  value       = "https://buildkite.com/buildbarn/${buildkite_pipeline.action_router.slug}"
}

output "local_agent_token" {
  description = "Credential for the local Buildkite self-hosted agent."
  value       = buildkite_cluster_agent_token.local.token
  sensitive   = true
}
