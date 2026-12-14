cask "respite" do
  version "1.0.1"
  sha256 "a066e4c32359901aa5620173af32c62beeb771f6d2851b8d4f214c85ed0a0120"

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

  # Respite isn't notarized yet; clear the download flag so it opens without the Gatekeeper prompt.
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/Respite.app"]
  end

end
