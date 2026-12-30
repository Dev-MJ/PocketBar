cask "pocketbar" do
  version "0.0.6,9"
  sha256 "ceae0a3fef9dbc49287e4903a37bdb871c4ac06be82695d79951a966ad131bcc"

  url "https://github.com/Dev-MJ/PocketBar/releases/download/v#{version.csv.first}/PocketBar-#{version.csv.first}-macOS-arm64.zip?build=#{version.csv.second}"
  name "PocketBar"
  desc "Organize and hide menu bar icons"
  homepage "https://github.com/Dev-MJ/PocketBar"

  livecheck do
    url "https://github.com/Dev-MJ/PocketBar/releases/latest/download/appcast.xml"
    strategy :sparkle
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "PocketBar.app"

  uninstall quit: "com.mj.pocketbar"

  zap trash: [
    "~/Library/Caches/com.mj.pocketbar",
    "~/Library/Preferences/com.mj.pocketbar.plist",
  ]
end
