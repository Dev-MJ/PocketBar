cask "pocketbar" do
  version "0.0.5"
  sha256 "a8bf03b28026b5010139e432c247eb264c1f43bf65593ee9f75599a7bb611669"

  url "https://github.com/Dev-MJ/PocketBar/releases/download/v#{version}/PocketBar-#{version}-macOS-arm64.zip"
  name "PocketBar"
  desc "Organize and hide menu bar icons"
  homepage "https://github.com/Dev-MJ/PocketBar"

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
