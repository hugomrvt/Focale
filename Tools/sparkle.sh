#!/bin/zsh
# Extract the verified distribution into a caller-owned temporary directory.
set -eu
cd "${0:A:h:h}"
version=2.11.0
digest=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
archive=".build/Sparkle-$version.tar.xz"
mkdir -p .build "$1"
if [[ ! -f "$archive" ]]; then
  curl --fail --location --proto '=https' --proto-redir '=https' --retry 2 \
    "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$1/download"
  echo "$digest  $1/download" | shasum -a 256 -c -
  mv "$1/download" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c -
tar -xJf "$archive" -C "$1"
