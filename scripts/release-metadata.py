"""Generate a release-specific Cask and a signed-archive Sparkle feed."""
from pathlib import Path
import hashlib
import plistlib
import re
import sys

folder = Path(sys.argv[1])
signature = sys.argv[2]
info = plistlib.loads((folder / "Update Scout.app/Contents/Info.plist").read_bytes())
version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
if not re.fullmatch(r"\d+\.\d+\.\d+", version) or not build.isdecimal():
    raise ValueError("Expected a stable numeric version and a numeric build")
if not re.fullmatch(r"[A-Za-z0-9+/]{86}==", signature):
    raise ValueError("Invalid Ed25519 signature")
archive = folder / "UpdateScout.zip"
sha = hashlib.sha256(archive.read_bytes()).hexdigest()
home = "https://github.com/farrukhaskari1/UpdateScout"
url = f"{home}/releases/download/v{version}/UpdateScout.zip"
(folder / "appcast.xml").write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel><title>Update Scout</title><item>
<title>Update Scout {version}</title>
<sparkle:version>{build}</sparkle:version>
<sparkle:shortVersionString>{version}</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
<enclosure url="{url}" length="{archive.stat().st_size}" type="application/octet-stream" sparkle:edSignature="{signature}"/>
</item></channel></rss>
''')
(folder / "update-scout.rb").write_text(f'''cask "update-scout" do
  version "{version}"
  sha256 "{sha}"

  url "{home}/releases/download/v#{{version}}/UpdateScout.zip"
  name "Update Scout"
  desc "Menu bar update checker for apps and developer tools"
  homepage "{home}"

  auto_updates true
  depends_on macos: ">= :ventura"

  app "Update Scout.app"
end
''')
