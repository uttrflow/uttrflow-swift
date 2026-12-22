cask "uttrflow",
  version: "26.1214.0",
  sha256: "pending",
  url: "https://github.com/uttrflow/releases/releases/latest/download/Uttrflow.dmg",
  name: "Uttrflow",
  homepage: "https://uttrflow.com",
  license: "MIT",
  license_file: "../LICENSE",
  cask_args: {
    :args: ["--force"],
  },
  pkgutil_callback: proc do
    # Clear quarantine after install
    system "sudo xattr -d com.apple.quarantine /Applications/Uttrflow.app" if ! system? "xattr -p com.apple.quarantine /Applications/Uttrflow.app"
  end

  postflight: proc do
    # Ensure app is executable and not quarantined
    system "sudo chmod -R u+x /Applications/Uttrflow.app"
    system "sudo xattr -r -d com.apple.quarantine /Applications/Uttrflow.app"
  end
