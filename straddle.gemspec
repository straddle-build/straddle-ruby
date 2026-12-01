# frozen_string_literal: true

require_relative "lib/straddle/version"

Gem::Specification.new do |spec|
  spec.name = "straddle"
  spec.version = Straddle::VERSION
  spec.summary = "Ruby library to access the Straddle API"
  spec.authors = ["Straddle API"]
  spec.license = "Apache-2.0"
  spec.homepage = "https://github.com/straddle-build/straddle-ruby"
  spec.metadata = {
    "homepage_uri" => "https://github.com/straddle-build/straddle-ruby",
    "source_code_uri" => "https://github.com/straddle-build/straddle-ruby",
    "bug_tracker_uri" => "https://github.com/straddle-build/straddle-ruby/issues",
    "changelog_uri" => "https://github.com/straddle-build/straddle-ruby/blob/main/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }
  spec.files = Dir[
    "lib/**/*.rb",
    "rbi/**/*.rbi",
    "sig/**/*.rbs",
    "sig/manifest.yaml",
    "README.md",
    "api.md",
    "SECURITY.md",
    "SKILL.md",
    "LICENSE",
    "CHANGELOG.md"
  ]
  spec.extra_rdoc_files = ["README.md"]
  spec.require_paths = ["lib"]
  spec.required_ruby_version = ">= 3.2"
end
