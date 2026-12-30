#!/bin/sh
# Installs the toolchain into ~/opt/snesdev (Linux x86_64): PVSnesLib 4.7.0 and
# the libretro SNES emulators the tests run, plus bsnes for accurate screenshots, and numpy, which
# tools/characters.py uses to draw the karts. Safe to run again.
# Every download is pinned to a version and checked against a SHA-256 before it is unpacked. To move to
# a newer version, change the version and its checksum together.
# `sh scripts/setup.sh --check` only reports whether everything is there.
set -eu
DIR="${SNESDEV:-$HOME/opt/snesdev}"
PVSNESLIB_VERSION=4.7.0
PVSNESLIB_SHA256=38cf14a60e6102e70fa2d2285d52c629ed2a6a9796e935b58859bfedbae88277
# The cores come from one tagged RetroArch release (about 274 MB, all cores in one file).
CORES_VERSION=1.22.2
CORES_SHA256=4b7ed8dc97d4bf035fce182c64b5658c7662e2e9e5d42129538afbd4b6096307
NUMPY_VERSION=2.3.5
CORES="snes9x2002 snes9x2005 snes9x bsnes"

# Stops, and deletes the file, when a download is not the recorded one.
verify() {
  got=$(sha256sum "$1" | cut -d ' ' -f 1)
  if [ "$got" != "$2" ]; then
    rm -f "$1"
    echo "checksum mismatch for $1: expected $2, got $got" >&2
    exit 1
  fi
}

missing=""
[ -x "$DIR/pvsneslib/devkitsnes/bin/816-tcc" ] || missing="$missing pvsneslib"
# Cores left by another version count as missing, so they are replaced.
installed_cores=$(cat "$DIR/cores/.version" 2>/dev/null || true)
need_cores=""
for c in $CORES; do
  if [ "$installed_cores" != "$CORES_VERSION" ] || [ ! -f "$DIR/cores/${c}_libretro.so" ]; then
    need_cores="$need_cores $c"
  fi
done
missing="$missing$need_cores"
python3 -c "import numpy" 2>/dev/null || missing="$missing numpy"

if [ "${1:-}" = "--check" ]; then
  if [ -n "$missing" ]; then
    echo "missing:$missing; run sh scripts/setup.sh" >&2
    exit 1
  fi
  echo "toolchain present in $DIR"
  exit 0
fi

mkdir -p "$DIR/cores"
if [ ! -x "$DIR/pvsneslib/devkitsnes/bin/816-tcc" ]; then
  curl -fsSL -o "$DIR/pvsneslib.zip" \
    "https://github.com/alekmaul/pvsneslib/releases/download/$PVSNESLIB_VERSION/pvsneslib_$(echo $PVSNESLIB_VERSION | tr -d .)_64b_linux_release.zip"
  verify "$DIR/pvsneslib.zip" "$PVSNESLIB_SHA256"
  unzip -q -o "$DIR/pvsneslib.zip" -d "$DIR"
  rm "$DIR/pvsneslib.zip"
fi
if [ -n "$need_cores" ]; then
  sevenzip=$(command -v 7z || command -v 7zz || command -v 7za || true)
  if [ -z "$sevenzip" ]; then
    echo "7-Zip is needed to unpack the emulator cores; install it (Debian and Ubuntu: apt install 7zip) and run again" >&2
    exit 1
  fi
  curl -fsSL -o "$DIR/cores.7z" "https://buildbot.libretro.com/stable/$CORES_VERSION/linux/x86_64/RetroArch_cores.7z"
  verify "$DIR/cores.7z" "$CORES_SHA256"
  names=""
  for c in $CORES; do names="$names ${c}_libretro.so"; done
  # shellcheck disable=SC2086
  "$sevenzip" e -y -r -o"$DIR/cores" "$DIR/cores.7z" $names >/dev/null
  rm "$DIR/cores.7z"
  for c in $CORES; do
    [ -f "$DIR/cores/${c}_libretro.so" ] || { echo "${c}_libretro.so is not in the cores release" >&2; exit 1; }
  done
  echo "$CORES_VERSION" > "$DIR/cores/.version"
fi
python3 -c "import numpy" 2>/dev/null || python3 -m pip install --user "numpy==$NUMPY_VERSION"
echo "toolchain installed in $DIR"
