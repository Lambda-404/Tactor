cask "tactor" do
  version "2.0.0"
  sha256 :no_check

  url "https://github.com/Lambda-404/Tactor/releases/download/v#{version}/Tactor-v#{version}.dmg"
  name "Tactor"
  desc "Transform iPad into a graphics tablet and multi-touch trackpad for Mac"
  homepage "https://github.com/Lambda-404/Tactor"

  livecheck do
    url :url
    strategy :github_latest
  end

  # Sparkle auto-updates are not bundled yet; update manually via brew upgrade --cask
  depends_on macos: ">= :sonoma"

  app "Tactor.app"

  zap trash: [
    "~/Library/Application Support/Tactor",
    "~/Library/Caches/com.tactor.MacHost",
    "~/Library/Preferences/com.tactor.MacHost.plist",
  ]
end
