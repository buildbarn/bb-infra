output "action_router_pipeline_url" {
  description = "Buildkite pipeline created for bb-action-router."
  value       = "https://buildkite.com/buildbarn/${buildkite_pipeline.action_router.slug}"
}
