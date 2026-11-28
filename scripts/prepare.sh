#!/usr/bin/env bash
# Prepare the magpie source tree for the iOS build: fetch upstream at the
# pinned version, lay our mobile shim inside it as package ./mobile.
set -euo pipefail

MAGPIE_VERSION="${MAGPIE_VERSION:-v0.1.4984}"

rm -rf magpie-src
mkdir magpie-src
curl -sL "https://codeload.github.com/yetone/magpie/tar.gz/refs/tags/${MAGPIE_VERSION}" \
  | tar xz -C magpie-src --strip-components=1
cp -R mobile/ magpie-src/mobile/

echo "prepared magpie ${MAGPIE_VERSION} with mobile shim"
