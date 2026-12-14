cask "respite" do
  version "1.0.0"
  sha256 "340a34d774de7cd3e2f393e8139eaa24efd056afdf444c4951791283a28aae59"

  url "https://github.com/aymendn/respite/releases/download/v#{version}/Respite-#{version}.dmg"
  name "Respite"
  desc "Calm focus timer for the menu bar with full-screen breaks"
  homepage "https://github.com/aymendn/respite"

  depends_on macos: :sonoma

  app "Respite.app"

  uninstall quit: "app.respite.mac"

  zap trash: [
    "~/Library/Logs/Respite",
    "~/Library/Preferences/app.respite.mac.plist",
  ]

  caveats <<~EOS
    Respite isn't notarized yet. If macOS blocks the first launch, open
    System Settings → Privacy & Security and click "Open Anyway".
  EOS
end
