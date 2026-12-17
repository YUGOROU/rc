#!/bin/sh
#
# flash.sh - program a built bitstream onto the Tang Nano 4K.
#
# Usage:
#   tools/flash.sh <project-dir>            # write to SPI flash (persistent, survives power cycle)
#   tools/flash.sh <project-dir> --sram     # load into SRAM (volatile, lost on power-down)
#
# Requires openFPGALoader (`brew install openfpgaloader`). The board is the
# onboard FT2232 JTAG, so no external programmer is needed; board id `tangnano4k`
# is overridable with BOARD=.
#
# DRY_RUN=1 prints the command without programming.
#
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DIR=${1:-}
TARGET=${2:-flash}
BOARD=${BOARD:-tangnano4k}

if [ -z "$DIR" ]; then
    echo "usage: tools/flash.sh <project-dir> [--sram]" >&2
    exit 2
fi
DIR=$(cd "$DIR" && pwd)

if [ -n "${GPRJ:-}" ]; then
    GPRJ_PATH=$GPRJ
elif [ "$(ls "$DIR"/*.gprj 2>/dev/null | wc -l | tr -d ' ')" = "1" ]; then
    GPRJ_PATH=$(ls "$DIR"/*.gprj)
else
    echo "error: expected exactly one *.gprj in $DIR (set GPRJ= to choose)" >&2
    exit 2
fi
STEM=$(basename "${GPRJ_PATH%.gprj}")
FS="$DIR/impl/pnr/$STEM.fs"

[ -f "$FS" ] || { echo "error: no bitstream at $FS (run tools/build.sh first)" >&2; exit 1; }
command -v openFPGALoader >/dev/null 2>&1 || {
    echo "error: openFPGALoader not found (brew install openfpgaloader)" >&2; exit 1; }

case "$TARGET" in
    --sram|sram) set -- -b "$BOARD" "$FS" ;;   # volatile: load into SRAM
    *)           set -- -b "$BOARD" -f --verify "$FS" ;; # persistent: write + read back SPI flash
esac

if [ "${DRY_RUN:-0}" = "1" ]; then
    echo "openFPGALoader $*"
    exit 0
fi

echo "==> openFPGALoader $*"
exec openFPGALoader "$@"
