# Written by packaging/homebrew/publish.py in edudar/covane; edit the template there.
class Covane < Formula
  desc "Static HTML coverage reports from llvm-cov exports"
  homepage "https://github.com/edudar/covane"
  url "@URL@"
  sha256 "@SHA256@"
  license "Apache-2.0"

  depends_on macos: :sequoia

  def install
    bin.install "covane-#{version}-macos/bin/covane"
  end

  test do
    # With no arguments the command prints its usage and exits 64.
    assert_match "usage: covane", shell_output("#{bin}/covane 2>&1", 64)
  end
end
