require "open3"

class GitHubRelease
  REPO = "nateware/redis-objects"

  def initialize(version)
    @version = version
    @tag = "v#{version}"
  end

  def notes(changelog)
    section = changelog.split(/^==[ \t]+/).find do |entry|
      entry.lines.first.to_s.split.first == @version.to_s
    end
    body = section.to_s.lines.drop(1).join.strip
    raise "Missing or empty CHANGELOG.rdoc entry for #{@tag}" if body.empty?
    body
  end

  def check!
    notes(File.read("CHANGELOG.rdoc"))
    unless system("gh", "auth", "status", "--hostname", "github.com", "--active", out: File::NULL)
      raise "Install GitHub CLI and run gh auth login --hostname github.com"
    end
  end

  def publish
    url, error, status = Open3.capture3("gh", "release", "view", @tag, "--repo", REPO, "--json", "url", "--jq", ".url")
    return url.strip if status.success?
    raise error unless error.strip == "release not found"

    changelog, status = Open3.capture2("git", "show", "#{@tag}:CHANGELOG.rdoc")
    raise "Cannot read CHANGELOG.rdoc from #{@tag}" unless status.success?

    command = ["gh", "release", "create", @tag, "--repo", REPO, "--verify-tag",
               "--title", "redis-objects #{@version}", "--notes-file", "-"]
    command << "--prerelease" if @version.prerelease?
    url, error, status = Open3.capture3(*command, stdin_data: notes(changelog))
    raise "gh release create failed: #{error}" unless status.success?
    url.strip
  end
end
