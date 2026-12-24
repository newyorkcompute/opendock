#!/usr/bin/env python3
"""Prints line coverage per module, and fails when one drops below its minimum.

    swift test --enable-code-coverage
    scripts/coverage.py "$(swift test --show-codecov-path)" [--files] [--summary FILE]

`make coverage` runs both. The report is the JSON SwiftPM exports from llvm-cov. It only knows
about modules that are linked into a test target, so the others are listed as "not linked
into tests" instead of being left out.
"""

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# The lowest line coverage CI accepts, in percent. Only modules made of testable logic have one:
# views and the dock panel need a screen. Raise a number when coverage has grown past it.
MINIMUM = {
    "DockCore": 95,
    "ScriptedWidgetRuntime": 90,
}


def modules():
    """Every module's name and its source folder, relative to the repo root."""
    folders = [p for p in (ROOT / "Sources").iterdir() if p.is_dir() and p.name != "Widgets"]
    folders += [p for p in (ROOT / "Sources" / "Widgets").iterdir() if p.is_dir()]
    folders.append(ROOT / "App" / "OpenDock")
    return {p.name: p.relative_to(ROOT).as_posix() for p in sorted(folders)}


def load(report):
    """Covered and total lines per source file, keyed by path relative to the repo root."""
    files = {}
    for entry in json.loads(Path(report).read_text())["data"][0]["files"]:
        try:
            path = Path(entry["filename"]).resolve().relative_to(ROOT).as_posix()
        except ValueError:
            continue
        lines = entry["summary"]["lines"]
        files[path] = (lines["covered"], lines["count"])
    return files


def percent(covered, count):
    return 100 * covered / count if count else 100.0


def main():
    parser = argparse.ArgumentParser(description="Line coverage per module.")
    parser.add_argument("report", help='the path from "swift test --show-codecov-path"')
    parser.add_argument("--files", action="store_true", help="also list each file, least covered first")
    parser.add_argument("--summary", help="append the table to this file, as Markdown")
    args = parser.parse_args()

    files = load(args.report)
    rows, failures = [], []
    for name, folder in modules().items():
        measured = [lines for path, lines in files.items() if path.startswith(folder + "/")]
        minimum = MINIMUM.get(name)
        if not measured:
            rows.append((name, "not linked into tests", "", ""))
            if minimum is not None:
                failures.append(f"{name} has a minimum of {minimum}% but isn't in the report")
            continue
        covered = sum(lines[0] for lines in measured)
        count = sum(lines[1] for lines in measured)
        value = percent(covered, count)
        rows.append((name, f"{value:.1f}%", f"{covered}/{count}", f"{minimum}%" if minimum else ""))
        if minimum is not None and value < minimum:
            failures.append(f"{name} is at {value:.1f}%, below its minimum of {minimum}%")

    header = ("Module", "Line coverage", "Lines", "Minimum")
    widths = [max(len(row[i]) for row in [header, *rows]) for i in range(len(header))]
    for row in [header, *rows]:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())

    if args.files:
        print()
        for path, (covered, count) in sorted(files.items(), key=lambda file: percent(*file[1])):
            if not path.startswith("Tests/"):
                print(f"{percent(covered, count):6.1f}%  {count - covered:4} lines missed  {path}")

    if args.summary:
        with open(args.summary, "a") as summary:
            summary.write("### Coverage\n\n")
            for row in [header, ("---",) * len(header), *rows]:
                summary.write("| " + " | ".join(row) + " |\n")

    for failure in failures:
        print(f"error: {failure}", file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
