#!/bin/sh
#
# build.sh - headless Gowin build for a project in this repo.
#
# Usage:
#   tools/build.sh <project-dir>        # synthesis + place&route + bitstream, then timing check
#   tools/build.sh <project-dir> syn    # synthesis only
#   tools/build.sh <project-dir> pnr    # place & route only (after a synth)
#
# <project-dir> is a directory holding exactly one *.gprj (override with GPRJ=).
# The build log is written to <project-dir>/build.log.
#
# Uses the pipe method documented in a2fpga_core docs/setup-gowin-cli.md:
#   echo 'open_project X.gprj
#   run all
#   exit' | gw_sh
# Never use `gw_sh -exit -e ...`: it does not work reliably here.
#
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DIR=${1:-}
MODE=${2:-all}

if [ -z "$DIR" ]; then
    echo "usage: tools/build.sh <project-dir> [syn|pnr|all]" >&2
    exit 2
fi

DIR=$(cd "$DIR" && pwd)

if [ -n "${GPRJ:-}" ]; then
    GPRJ_PATH=$GPRJ
elif [ "$(ls "$DIR"/*.gprj 2>/dev/null | wc -l | tr -d ' ')" = "1" ]; then
    GPRJ_PATH=$(ls "$DIR"/*.gprj)
else
    echo "error: expected exactly one *.gprj in $DIR (found: $(ls "$DIR"/*.gprj 2>/dev/null | wc -l | tr -d ' '))" >&2
    echo "       set GPRJ=<file.gprj> to choose one" >&2
    exit 2
fi

PROJ=$(basename "$GPRJ_PATH")
STEM=${PROJ%.gprj}
LOG="$DIR/build.log"
TCL="$DIR/build.tcl"

echo "==> $PROJ ($MODE) in $DIR"

# Project options live in the .gprj as <Option name="k" value="v"/> entries.
# This gw_sh ignores the <OptionInfo> block when opened from the CLI, so replay
# them as `set_option -k v` (they then land in impl/pnr/device.cfg as expected,
# e.g. use_done_as_gpio -> `set DONE regular_io = true`).
{
    printf 'open_project %s\n' "$PROJ"
    sed -n 's|.*<Option name="\([A-Za-z0-9_]*\)" value="\([^"]*\)".*|set_option -\1 {\2}|p' \
        "$GPRJ_PATH"
    printf 'run %s\nexit\n' "$MODE"
} > "$TCL"

set +e
( cd "$DIR" && "$ROOT/tools/gwsh" < "$TCL" ) > "$LOG" 2>&1
rc=$?
set -e

# gw_sh exits 0 even when a step failed, so the log is the real signal.
if grep -qE '(^|[^A-Z])ERROR' "$LOG"; then
    echo "--- errors ---" >&2
    grep -E '(^|[^A-Z])ERROR' "$LOG" >&2
    echo "BUILD FAILED (see $LOG)" >&2
    exit 1
fi
if [ "$rc" -ne 0 ]; then
    echo "gw_sh exited $rc (see $LOG)" >&2
    exit 1
fi
grep -E '^WARN' "$LOG" | sort -u | sed 's/^/    /' || true
echo "==> $MODE ok (log: $LOG)"

[ "$MODE" = "all" ] || exit 0

FS="$DIR/impl/pnr/$STEM.fs"
if [ ! -f "$FS" ]; then
    echo "error: no bitstream at $FS" >&2
    exit 1
fi
echo "==> bitstream: $FS ($(wc -c < "$FS" | tr -d ' ') bytes)"

echo
"$ROOT/tools/timing_check.py" "$DIR"
