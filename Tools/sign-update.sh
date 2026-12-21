#!/bin/zsh
# Run after stapling. Nothing is uploaded or published here.
set -eu
cd "${0:A:h:h}"
version=$(plutil -extract FocaleRelease raw Resources/Info.plist)
build=$(plutil -extract CFBundleVersion raw Resources/Info.plist)
bundle=$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
name="Focale-$version"
image="Distribution/$name.dmg"
temp=$(mktemp -d "$PWD/.package.XXXXXXXX")
trap 'rm -rf -- "$temp"' EXIT
zsh Tools/sparkle.sh "$temp/sdk"
bin="$temp/sdk/bin"
[[ "$("$bin/generate_keys" --account "$bundle" -p)" == "$(plutil -extract SUPublicEDKey raw Resources/Info.plist)" ]] || {
  echo "The update signing key does not match the application." >&2
  exit 1
}
developer='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
codesign --verify --strict --all-architectures -R="$developer" Focale.app
team=$(codesign -dv Focale.app 2>&1 | sed -n 's/^TeamIdentifier=//p')
[[ "$team" =~ '^[A-Z0-9]{10}$' ]]
requirement="$developer and certificate leaf[subject.OU] = \"$team\""
codesign --verify --strict -R="$requirement" "$image"
mkdir "$temp/volume"
hdiutil attach -nobrowse -readonly -mountpoint "$temp/volume" "$image" >/dev/null
{
  app="$temp/volume/Focale.app"
  codesign --verify --strict --deep --all-architectures "$app"
  codesign --verify --all-architectures -R="$requirement and identifier \"$bundle\"" "$app"
  cmp Resources/Info.plist "$app/Contents/Info.plist"
  diff -qr --no-dereference Focale.app "$app"
} always {
  hdiutil detach -quiet "$temp/volume"
}
signature=$("$bin/sign_update" --account "$bundle" -p "$image")
"$bin/sign_update" --account "$bundle" --verify "$image" "$signature"
cat > "$temp/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Focale for macOS</title>
    <sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>
    <item>
      <title>Focale $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/hugomrvt/Focale/releases/download/v$version/$name.dmg"
        length="$(stat -f %z "$image")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
"$bin/sign_update" --account "$bundle" "$temp/appcast.xml"
"$bin/sign_update" --account "$bundle" --verify "$temp/appcast.xml"
xmllint --noout "$temp/appcast.xml"
mv "$temp/appcast.xml" Distribution/
(cd Distribution && shasum -a 256 "$name.dmg" "$name.pkg" "$name-Sources.zip" appcast.xml > "SHA256-$version.txt")
