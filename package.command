#!/bin/zsh
set -eu
cd "${0:A:h}"
./test.command
./build.command

temp=$(mktemp -d "$PWD/.package.XXXXXXXX")
trap 'rm -rf -- "$temp"' EXIT
version=$(plutil -extract FocaleRelease raw Focale.app/Contents/Info.plist)
minimum=$(plutil -extract LSMinimumSystemVersion raw Focale.app/Contents/Info.plist)
name="Focale-$version"
mkdir -p "$temp/volume" Distribution
ditto --norsrc Focale.app "$temp/volume/Focale.app"

# Keep the installer in Applications even when another build exists in Downloads.
pkgbuild --analyze --root "$temp/volume" "$temp/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$temp/components.plist"
pkgbuild --root "$temp/volume" --component-plist "$temp/components.plist" \
    --identifier local.focale.portrait.pkg --version "$version" --install-location /Applications "$temp/Focale.pkg"
plutil -create xml1 "$temp/requirements.plist"
plutil -insert os -array "$temp/requirements.plist"
plutil -insert os.0 -string "$minimum" "$temp/requirements.plist"
productbuild --synthesize --product "$temp/requirements.plist" --package "$temp/Focale.pkg" "$temp/installer.xml"
sed -i '' 's|<installer-gui-script minSpecVersion="2">|&<title>Focale</title>|' "$temp/installer.xml"
(cd "$temp" && productbuild --distribution installer.xml "$name.pkg")
pkgutil --expand-full "$temp/$name.pkg" "$temp/expanded"
diff -qr "$temp/volume" "$temp/expanded/Focale.pkg/Payload"
codesign --verify --strict --all-architectures "$temp/expanded/Focale.pkg/Payload/Focale.app"

ln -s /Applications "$temp/volume/Applications"
cp -X Docs/Guide.md "$temp/volume/Focale Guide.md"
mkdir -p "$temp/volume/Images"
cp -X Docs/Images/{original.jpg,mask.png,compare.png} "$temp/volume/Images/"
hdiutil create -quiet -volname Focale -fs HFS+ -format UDZO -srcfolder "$temp/volume" "$temp/$name.dmg"
hdiutil verify -quiet "$temp/$name.dmg"

# Only include project files in the source archive.
src="$temp/$name-Sources"
mkdir -p "$src"/{Resources,Sources,Tests,Tools}
cp -X LICENSE README.md CHANGELOG.md CONTRIBUTING.md .swift-format {build,test,package}.command "$src/"
cp -X Sources/*.swift "$src/Sources/"
cp -X Tests/*.swift "$src/Tests/"
cp -X Tools/convert_super_resolution.py "$src/Tools/"
cp -X Resources/{Focale.icns,Info.plist,Depth-LICENSE.txt,SuperResolution-LICENSE.txt} "$src/Resources/"
for model in Depth SuperResolution; do
  ditto --norsrc "Resources/$model.mlpackage" "$src/Resources/$model.mlpackage"
done
mkdir -p "$src/Docs/Images"
cp -X Docs/{Guide,Testing}.md "$src/Docs/"
cp -X Docs/Images/{editor.png,mask.png,compare.png,original.jpg,baryta.jpg,sage.jpg,open-sea.jpg} "$src/Docs/Images/"
(cd "$temp" && zip -qrX "$name-Sources.zip" "$name-Sources" -x '*/.DS_Store' '*/._*')
unzip -tq "$temp/$name-Sources.zip"
mv "$temp/$name.pkg" "$temp/$name.dmg" "$temp/$name-Sources.zip" Distribution/
(cd Distribution && shasum -a 256 "$name.dmg" "$name.pkg" "$name-Sources.zip" > "SHA256-$version.txt")
echo "Installers and sources ready in $PWD/Distribution"
