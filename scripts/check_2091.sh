#!/usr/bin/env bash
# Syntax-check NA Frame Counter against the Geometry Dash 2.2091 (Geode v6) bindings.
#
# This does not produce a shippable .geode (you still need `geode build` with the
# Geode v6.1.0 SDK for that) but it catches almost all v5 -> v6 API breakage:
#   * gnustl types (gd::string / gd::vector / gd::unordered_set) no longer existing
#   * std::filesystem no longer being part of the SDK surface (asp::fs instead)
#   * changed prototypes (PlayLayer::init, SliderNode::linkLabel, ...)
#   * members that were renamed/removed for 2.2091
#
# Requirements: git, cmake >= 3.25, a C++23 compiler (clang >= 19 preferred; a
# recent zig/clang that understands -fdeclspec), and network access to GitHub.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${WORK:-${TMPDIR:-/tmp}/nafc-check-2091}"
GD_VERSION="2.2091"
CXX="${CXX:-$(command -v clang++ || command -v g++ || true)}"

if [ -z "$CXX" ]; then
    echo "error: no C++ compiler found (set CXX=/path/to/clang++)" >&2
    exit 1
fi

mkdir -p "$WORK"

fetch() { # fetch <url> <dir>
    local url="$1" dir="$2"
    if [ ! -d "$dir" ]; then
        echo "==> fetching $(basename "$dir")"
        git clone --depth 1 "$url" "$dir" >/dev/null 2>&1
    fi
}

fetch https://github.com/geode-sdk/geode.git "$WORK/geode"
fetch https://github.com/geode-sdk/bindings.git "$WORK/bindings"
fetch https://github.com/geode-sdk/TulipHook.git "$WORK/tulip"
fetch https://github.com/geode-sdk/result.git "$WORK/result"
fetch https://github.com/geode-sdk/json.git "$WORK/json"
fetch https://github.com/geode-sdk/nontype_functional.git "$WORK/nontype"
fetch https://github.com/fmtlib/fmt.git "$WORK/fmt"
fetch https://github.com/dankmeme01/asp2.git "$WORK/asp"
fetch https://github.com/dankmeme01/arc.git "$WORK/arc"

SDK="$WORK/sdk"
GEN="$WORK/gen"
mkdir -p "$SDK" "$GEN"

echo "==> generating $GD_VERSION headers"
# The codegen tool lives in the bindings repo and builds with plain CMake.
if [ ! -x "$WORK/codegen/Codegen" ]; then
    cmake -S "$WORK/bindings/codegen" -B "$WORK/codegen-build" -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$WORK/codegen-build" --parallel >/dev/null
    cp "$WORK/codegen-build/Codegen" "$WORK/codegen/Codegen"
fi

"$WORK/codegen/Codegen" Android64 "$WORK/bindings/bindings/$GD_VERSION" "$GEN" >/dev/null

rm -rf "$SDK"
mkdir -p "$SDK"
cp -r "$WORK/geode/loader/include/." "$SDK/"
cp -r "$GEN/Geode/." "$SDK/Geode/"
cp -r "$WORK/bindings/bindings/include/Geode/." "$SDK/Geode/"
mkdir -p "$SDK/asp" && cp -r "$WORK/asp/include/asp/." "$SDK/asp/"

INCLUDES=(
    -I"$SDK"
    -I"$SDK/Geode/cocos/include"
    -I"$SDK/Geode/cocos/extensions"
    -I"$SDK/Geode/fmod"
    -I"$WORK/tulip/include"
    -I"$WORK/result/include"
    -I"$WORK/json/include"
    -I"$WORK/nontype/include"
    -I"$WORK/arc/include"
    -I"$WORK/asp/include"
    -I"$ROOT/src"
    -isystem "$WORK/fmt/include"
)

DEFINES=(
    -DANDROID -D__ANDROID__ -D__aarch64__
    -DGEODE_COMP_GD_VERSION=22091
    -DGEODE_GD_VERSION=2.2091
)

status=0
for src in "$ROOT"/src/*.cpp "$ROOT"/src/*/*.cpp; do
    printf '  %-40s' "${src#"$ROOT"/}"
    if "$CXX" -std=c++23 -fsyntax-only "${DEFINES[@]}" "${INCLUDES[@]}" "$src" 2>"$WORK/last.log"; then
        echo "ok"
    else
        echo "FAILED"
        grep -E "error:" "$WORK/last.log" | head -20
        status=1
    fi
done

echo
if [ "$status" -eq 0 ]; then
    echo "All sources are compatible with GD $GD_VERSION bindings."
else
    echo "Compatibility errors found (see above)." >&2
fi
exit "$status"
