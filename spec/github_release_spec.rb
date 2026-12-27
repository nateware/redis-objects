require_relative "spec_helper"
require_relative "../tasks/github_release"

describe GitHubRelease do
  before do
    @release = GitHubRelease.new(Gem::Version.new("2.1.0"))
  end

  it "extracts only the exact version and preserves paragraphs and issue references" do
    changelog = <<~RDOC
      = Changelog
      == 2.1.01
      Other version
      == 2.1.0 (27 Dec 2026)

      * First change [#123]

      * Second change

      == 2.1.0.beta
      Older notes
    RDOC
    @release.notes(changelog).should == "* First change [#123]\n\n* Second change"
  end

  it "rejects missing or empty release notes" do
    should.raise(RuntimeError) { @release.notes("== 2.1.0.beta\nBeta notes") }
    should.raise(RuntimeError) { @release.notes("== 2.1.0\n\n== 2.0.0\nOld notes") }
  end
end
