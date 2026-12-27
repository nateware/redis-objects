require "bundler/gem_tasks"

desc "run all the specs"
task :test do
  sh "bacon spec/*_spec.rb"
end
task :default => :test
task :spec => :test

desc "Show commits since the latest stable release on this branch"
task :changelog do
  tags = `git tag --merged HEAD --sort=-version:refname`
  abort "Could not list Git tags" unless $?.success?
  latest = tags.lines.map(&:chomp).find { |tag| tag.match?(/\Av\d+\.\d+\.\d+\z/) }
  sh "git", "log", "--pretty=format:* %s %b [%an]", latest ? "#{latest}..HEAD" : "HEAD"
end

require_relative "tasks/github_release"

namespace :release do
  github = GitHubRelease.new(Bundler::GemHelper.gemspec.version)

  desc "Preview the GitHub release notes for the current gem version"
  task :notes do
    puts github.notes(File.read("CHANGELOG.rdoc"))
  end

  task :check_github do
    github.check!
  end

  desc "Publish the current tag's GitHub release without pushing the gem again"
  task :github => :check_github do
    puts github.publish
  end

  # Match Bundler's gem_push switch so a tag-only release stays tag-only.
  unless %w[n no nil false off 0].include?(ENV["gem_push"].to_s.downcase)
    Rake::Task["release:guard_clean"].enhance(["release:check_github"])
    Rake::Task["release"].enhance do
      begin
        Rake::Task["release:github"].invoke
      rescue StandardError
        warn "The gem was pushed. Retry only GitHub with bundle exec rake release:github."
        raise
      end
    end
  end
end
