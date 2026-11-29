#!/usr/bin/env bash
# Prepare the magpie source tree for the iOS build:
#   1. fetch upstream at the pinned version (or MAGPIE_SRC_DIR for local runs)
#   2. turn off upstream's macOS-only cgo files (AppKit/ServiceManagement/
#      FSEvents/CoreServices don't exist in the iOS SDK) so their no-cgo
#      fallbacks compile instead — the same file set a CGO_ENABLED=0 build uses
#   3. add golang.org/x/mobile to the module graph, which gomobile bind requires
#   4. lay our mobile shim inside it as package ./mobile
set -euo pipefail
cd "$(dirname "$0")/.."

MAGPIE_VERSION="${MAGPIE_VERSION:-v0.1.4987}"
X_MOBILE_VERSION="${X_MOBILE_VERSION:-v0.0.0-20261117202452-47699113848a}"

rm -rf magpie-src
mkdir magpie-src
if [ -n "${MAGPIE_SRC_DIR:-}" ]; then
  # local testing: build from a checkout already on disk instead of the network
  (cd "$MAGPIE_SRC_DIR" && tar cf - --exclude=.git --exclude=build .) | tar xf - -C magpie-src
else
  curl -fsSL --retry 3 "https://codeload.github.com/yetone/magpie/tar.gz/refs/tags/${MAGPIE_VERSION}" \
    | tar xz -C magpie-src --strip-components=1
fi

# sed_i works on GNU sed (Linux, Git Bash) and BSD sed (macOS CI runners)
sed_i() {
  if sed --version >/dev/null 2>&1; then sed -i "$1" "$2"; else sed -i '' "$1" "$2"; fi
}

# iosify FILE — a //go:build darwin && cgo file whose iOS alternative is its
# package's !darwin||!cgo fallback: exclude it here (GOOS=ios sets the darwin
# tag too, so it would otherwise compile against macOS frameworks). Fails
# loudly when upstream changed the line, so a version bump can't silently
# lose the exclusion.
iosify() {
  grep -q '^//go:build darwin && cgo$' "magpie-src/$1" || {
    echo "prepare: constraint drift in $1" >&2
    exit 1
  }
  sed_i 's#^//go:build darwin && cgo$#//go:build darwin \&\& cgo \&\& !ios#' "magpie-src/$1"
}

# the fallbacks' own constraint: also compile under GOOS=ios
other_ios() {
  grep -q '^//go:build !darwin || !cgo$' "magpie-src/$1" || {
    echo "prepare: constraint drift in $1" >&2
    exit 1
  }
  sed_i 's#^//go:build !darwin || !cgo$#//go:build !darwin || !cgo || ios#' "magpie-src/$1"
}

iosify internal/gui/dockflap_darwin.go
other_ios internal/gui/dockflap_other.go
iosify internal/gui/trayimage_darwin.go
iosify internal/gui/trayimage_click_darwin.go
other_ios internal/gui/trayimage_other.go
iosify internal/gui/terminal_apps_darwin.go
other_ios internal/gui/terminal_apps_other.go
iosify internal/agent/applink_darwin.go
grep -q '^//go:build !windows && !(darwin && cgo)$' magpie-src/internal/agent/applink_other.go || {
  echo "prepare: constraint drift in internal/agent/applink_other.go" >&2
  exit 1
}
sed_i 's#^//go:build !windows && !(darwin && cgo)$#//go:build !windows \&\& (!(darwin \&\& cgo) || ios)#' magpie-src/internal/agent/applink_other.go
iosify internal/autostart/autostart_sm_darwin.go # its legacyStatus var already defaults to "unknown"
iosify internal/awake/nap_darwin.go
other_ios internal/awake/nap_other.go
iosify internal/dirent/watch_darwin.go
other_ios internal/dirent/watch_other.go
iosify internal/pii/guard/coreml/coreml_darwin.go
other_ios internal/pii/guard/coreml/coreml_other.go
iosify internal/proc/disclaim_darwin.go # posix_spawn flags it uses are macOS-only
other_ios internal/proc/disclaim_other.go # 它的兜底同样要 || ios(CI 二跑踩的坑:漏了它→ combinedOutputOwn undefined)

# 裸 .m 文件(无 cgo 条件):gui 包的 cgo Go 文件被排除后,该包在 iOS 下
# 「不再使用 cgo」,残留的 .m 会让 go build 直接报 Objective-C not allowed——
# 连同它一起移走(CI 首跑踩过的坑:本地 CGO=0 构建选不中 .m,查不出来)
test -f magpie-src/internal/gui/terminal_apps_darwin.m || {
  echo "prepare: terminal_apps_darwin.m 漂移" >&2
  exit 1
}
mv magpie-src/internal/gui/terminal_apps_darwin.m magpie-src/internal/gui/terminal_apps_darwin.m.ios-off

# gomobile bind refuses to run unless x/mobile resolves in this module
(cd magpie-src && go get "golang.org/x/mobile@${X_MOBILE_VERSION}")

# lay our mobile shim inside it as package ./mobile — target removed first,
# so both GNU and BSD cp mean the same thing whatever the source tree brought
rm -rf magpie-src/mobile
cp -R mobile magpie-src/mobile

test -f magpie-src/mobile/mobile.go
echo "prepared magpie ${MAGPIE_VERSION} with mobile shim for iOS"
