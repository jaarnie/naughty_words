# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

# RuboCop lives in the :lint bundle group because it needs a newer Ruby than
# this gem supports (see Gemfile). When that group is not installed -- the CI
# test matrix on Ruby 3.1/3.2 -- skip the task instead of failing to load.
begin
  require "rubocop/rake_task"

  RuboCop::RakeTask.new

  task default: %i[spec rubocop]
rescue LoadError
  task default: :spec
end
