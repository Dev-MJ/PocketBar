cask "pocketbar" do
  version "0.0.7,10"
  sha256 "f268c22d405f0c7ef789c0ed0bb7a9b75f30bcce63795ae840666a75080f63ec"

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
