lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'trailblazer/activity/version'

Gem::Specification.new do |spec|
  spec.name          = "trailblazer-activity"
  spec.version       = Trailblazer::Version::Activity::VERSION
  spec.authors       = ["Nick Sutterer"]
  spec.email         = ["apotonick@gmail.com"]

  spec.summary       = %q{Runtime code for Trailblazer activities.}
  spec.homepage      = "https://trailblazer.to"
  spec.licenses      = ["LGPL-3.0"]

  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test)/})
  end
  spec.require_paths = ["lib"]

  spec.add_dependency "trailblazer-circuit", "~> 1.0"
  spec.add_development_dependency "bundler"
  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "minitest-line"
  spec.add_development_dependency "rake"
  spec.add_development_dependency "trailblazer-core-utils", ">= 0.0.10", "< 0.1.0"

  spec.required_ruby_version = ">= 3.3.0"
end
