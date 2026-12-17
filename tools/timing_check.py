#!/usr/bin/env python3
"""Check a Gowin P&R timing report and fail on anything that is not clean.

Usage:
    tools/timing_check.py <project-dir-or-report.html>

With no argument, looks for impl/pnr/*_tr_content.html under the current dir.

Clean means, per docs/setup-gowin-cli.md: 0 setup-violated endpoints,
0 hold-violated endpoints, Actual Fmax >= Constraint for every clock and
Endpoints TNS = 0.
"""
from __future__ import annotations

import glob
import html
import re
import sys
from pathlib import Path


def find_report(arg: str | None) -> Path:
    if arg:
        p = Path(arg)
        if p.is_file():
            return p
        cands = sorted(glob.glob(str(p / "impl/pnr/*_tr_content.html")))
        if len(cands) == 1:
            return Path(cands[0])
        if not cands:
            sys.exit(f"error: no impl/pnr/*_tr_content.html under {p} (run a build first)")
        sys.exit(f"error: several timing reports under {p}, name one explicitly")
    cands = sorted(glob.glob("impl/pnr/*_tr_content.html"))
    if not cands:
        sys.exit("error: no impl/pnr/*_tr_content.html here (run a build first)")
    return Path(cands[0])


def cells(fragment: str) -> list[str]:
    return [html.unescape(re.sub(r"<[^>]+>", "", c)).strip()
            for c in re.findall(r"<t[dh][^>]*>(.*?)</t[dh]>", fragment, re.S)]


def table_after(doc: str, marker: str) -> list[list[str]]:
    """Rows of the first <table> following the HTML marker text."""
    start = doc.find(marker)
    if start < 0:
        return []
    body = doc[start:]
    m = re.search(r"<table.*?</table>", body, re.S)
    if not m:
        return []
    rows = re.findall(r"<tr>(.*?)</tr>", m.group(0), re.S)
    return [cells(r) for r in rows if cells(r)]


def label_value(doc: str, label: str) -> float | None:
    m = re.search(r">" + re.escape(label) + r"</td>\s*<td[^>]*>([^<]*)</td>", doc)
    if not m:
        return None
    try:
        return float(m.group(1).strip())
    except ValueError:
        return None


def main() -> int:
    report = find_report(sys.argv[1] if len(sys.argv) > 1 else None)
    doc = report.read_text(encoding="utf-8", errors="replace")
    problems: list[str] = []

    setup = label_value(doc, "Numbers of Setup Violated Endpoints")
    hold = label_value(doc, "Numbers of Hold Violated Endpoints")
    print(f"timing report: {report}")
    for name, val in (("setup", setup), ("hold", hold)):
        if val is None:
            problems.append(f"{name} violation count missing from report")
            print(f"  {name}: ?")
        else:
            print(f"  {name} violated endpoints: {int(val)}")
            if val > 0:
                problems.append(f"{int(val)} {name}-violated endpoint(s)")

    fmax_rows = table_after(doc, "Max Frequency Summary")
    print("  clock              constraint   actual Fmax")
    for row in fmax_rows:
        # NO. | Clock Name | Constraint | Actual Fmax | Logic Level | Entity
        if len(row) < 4 or not re.match(r"^\d+$", row[0]):
            continue
        name, constraint, fmax = row[1], row[2], row[3]
        try:
            cons = float(re.sub(r"[^0-9.]", "", constraint))
            act = float(re.sub(r"[^0-9.]", "", fmax))
        except ValueError:
            problems.append(f"unparsable Fmax row for {name}: {row}")
            continue
        print(f"  {name:<18} {constraint:>10}   {fmax:>12}")
        if act < cons:
            problems.append(f"{name}: actual Fmax {act} MHz < constraint {cons} MHz")

    for row in table_after(doc, "Total Negative Slack Summary"):
        # Clock Name | Analysis Type | Endpoints TNS | Number of Endpoints
        if len(row) < 4 or row[1] not in ("Setup", "Hold"):
            continue
        name, kind, tns = row[0], row[1], row[2]
        try:
            tns_val = float(tns)
        except ValueError:
            problems.append(f"unparsable TNS row for {name} {kind}: {row}")
            continue
        print(f"  TNS {name} {kind:<5} = {tns}")
        if tns_val != 0.0:
            problems.append(f"{name} {kind}: TNS {tns_val} (expected 0.000)")

    if problems:
        print("\nTIMING FAIL")
        for p in problems:
            print(f"  - {p}")
        return 1
    print("\nTIMING CLEAN")
    return 0


if __name__ == "__main__":
    sys.exit(main())
