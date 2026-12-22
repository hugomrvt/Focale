#!/bin/zsh
set -eu
dir=${0:A:h}
temp=$(mktemp -d "${TMPDIR:-/tmp}/focale-tests.XXXXXXXX")
trap 'rm -rf -- "$temp"' EXIT
cache="${SWIFT_MODULECACHE_PATH:-$temp/modules}"
xcrun swiftc -module-cache-path "$cache" -swift-version 6 -strict-concurrency=complete -warnings-as-errors -O -parse-as-library \
    "$dir"/Sources/{Editor,PhotosImport,PhotoSources,PortraitEngine,ProgressiveBlur,DepthMap,MaskStroke,BatchExport,SavedStyle,PortableRecipe,PhotoProject,ContactSheet,Framing,ExportOptions,SuperResolution,Development,FilterPreset,PhotoProfiles,PrintLook,PrintFrame,PrintTextures}.swift \
    "$dir"/Tests/*.swift -o "$temp/check"
# Check startup without resources before compiling the bundled models.
"$temp/check" --without-upscaler
ditto --norsrc "$dir/Resources/Filters" "$temp/Filters"
cp -X "$dir/Docs/Images/original.jpg" "$temp/original.jpg"
for model in Depth SuperResolution; do
  xcrun coremlcompiler compile "$dir/Resources/$model.mlpackage" "$temp"
done
"$temp/check" "$@"
