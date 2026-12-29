# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

# RuboCop is in the :lint bundle group, which the CI test jobs do not install.
# Skip its task there instead of failing to load.
begin
  require "rubocop/rake_task"

  RuboCop::RakeTask.new

  task default: %i[spec rubocop]
rescue LoadError
  task default: :spec
end
