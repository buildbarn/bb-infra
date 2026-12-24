terraform {
  required_version = ">= 1.8.0, < 2.0.0"

  required_providers {
    buildkite = {
      source  = "buildkite/buildkite"
      version = "~> 1.31"
    }
  }
}

provider "buildkite" {
  organization = "buildbarn"
  # The provider reads BUILDKITE_API_TOKEN from the environment.
}
