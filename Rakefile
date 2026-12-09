# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rake/testtask'

Rake::TestTask.new(:test) do |t|
  t.libs << 'test'
  t.libs << 'lib'
  t.test_files = FileList['test/test_*.rb']
end

desc 'Run the dummy Rails app system tests against this checkout (latest Rails; needs Chrome)'
task :integration do
  Dir.chdir('test/dummy_rails_app') do
    Bundler.with_unbundled_env do
      sh 'bundle install'
      sh({ 'SIYOUSHO' => '1' }, 'bin/rails test:all')
    end
  end
end

# RuboCop is only in the main Gemfile; gemfiles/latest.gemfile, which CI uses
# to test against the newest dependencies, leaves it out and only runs
# `rake test`.
begin
  require 'rubocop/rake_task'
rescue LoadError
  desc 'Run RuboCop (not available in this bundle)'
  task(:rubocop) { abort 'RuboCop is not installed in this bundle; use the main Gemfile.' }
else
  RuboCop::RakeTask.new
end

task default: %i[test rubocop]
