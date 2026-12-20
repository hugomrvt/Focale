#!/bin/zsh
set -eu
cd "${0:A:h}"
temp=$(mktemp -d .focale.XXXXXXXX)
trap 'rm -rf -- "$temp"' EXIT
cache="${SWIFT_MODULECACHE_PATH:-$PWD/$temp/modules}"
app="$temp/Focale.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp -X Resources/Info.plist "$app/Contents/"
cp -X LICENSE Resources/Focale.icns "$app/Contents/Resources/"
for model in Depth SuperResolution; do
  cp -X "Resources/$model-LICENSE.txt" "$app/Contents/Resources/"
  xcrun coremlcompiler compile "Resources/$model.mlpackage" "$app/Contents/Resources"
  test -s "$app/Contents/Resources/$model.mlmodelc/weights/weight.bin"
done
binary="$app/Contents/MacOS/Focale"
for arch in arm64 x86_64; do
  xcrun swiftc -module-cache-path "$cache" -module-name Focale -swift-version 6 \
    -warnings-as-errors -parse-as-library -target "$arch-apple-macosx14.0" -O \
    Sources/*.swift -o "$temp/$arch"
done
xcrun lipo -create "$temp/arm64" "$temp/x86_64" -output "$binary"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
xcrun lipo "$binary" -verify_arch arm64
xcrun lipo "$binary" -verify_arch x86_64
mode=exclusive
function focale_expected_layout() {
  local previous_build="$1"
  case "$previous_build" in
    2|3)
      # Check every path, including empty folders, for builds without models.
      printf '%s\0' Focale.app Focale.app/Contents \
        Focale.app/Contents/{Info.plist,MacOS,MacOS/Focale,Resources,Resources/Focale.icns,_CodeSignature,_CodeSignature/CodeResources} ;;
    4) (cd "$temp" && find -s Focale.app \
      \( -path Focale.app/Contents/Resources/LICENSE \
      -o -path Focale.app/Contents/Resources/SuperResolution.mlmodelc \
      -o -path Focale.app/Contents/Resources/SuperResolution-LICENSE.txt \) -prune -o -print0) ;;
    5|6) (cd "$temp" && find -s Focale.app ! -path Focale.app/Contents/Resources/LICENSE -print0) ;;
    7) (cd "$temp" && find -s Focale.app -print0) ;;
    *) return 1 ;;
  esac
}
if [[ -e Focale.app ]]; then
  # Signature checks alone allow extra empty directories in an app bundle.
  [[ ! -L Focale.app && -f Focale.app/Contents/MacOS/Focale ]] &&
    cmp -s <(find -s Focale.app -print0) <(focale_expected_layout "$(plutil -extract CFBundleVersion raw Focale.app/Contents/Info.plist)") &&
    codesign --verify --strict -R='identifier "local.focale.portrait"' Focale.app || {
    echo "Focale.app contains unexpected files or folders. Move it before building again." >&2
    exit 1
  }
  mode=swap
fi
xcrun swift -module-cache-path "$cache" -e 'import Darwin
  let flag = CommandLine.arguments[2] == "swap" ? RENAME_SWAP : RENAME_EXCL
  if renamex_np(CommandLine.arguments[1], "Focale.app", UInt32(flag)) != 0 {
    perror("Focale.app")
    exit(1)
  }' "$app" "$mode"
echo "Application ready at $PWD/Focale.app"
