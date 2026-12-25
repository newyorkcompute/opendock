#!/usr/bin/env python3
"""Fails on SwiftUI effects that don't say why they're needed.

    scripts/lint-effects.py [FILE_OR_FOLDER ...]

The SwiftUI version of React's "you might not need an effect" rule. `onChange`, `onAppear`,
`onDisappear`, `onReceive`, and `task` run code because a view was drawn or a value changed,
which hides why something happened. Most of the time there's a better place for that code:

- a value that follows from other state: compute it where it's read
- a reaction to something the user did: do it in the action, or in the binding's setter
- work for a widget that isn't about its view: `DockWidget.placementsChanged`

Some effects are right, such as polling while a tile is on screen. Keep those, with the reason
in a comment above:

    // effect: samples only while the popover is open.
    .task { await monitor.autoRefresh() }

One comment covers the effects chained directly onto each other below it. `make lint` runs this.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDERS = ["Sources", "App"]

NAMES = "onChange|onAppear|onDisappear|onReceive|task"
# Chained onto a view, or called on self at the start of a line in an extension of View.
EFFECT = re.compile(
    rf"\.(?P<chained>{NAMES})\s*[({{]"
    rf"|^[ \t]*(?:return[ ]+)?(?P<bare>{NAMES})\s*(?:\{{|\((?=of:|id:|perform:|priority:))",
    re.MULTILINE)
REASON = re.compile(r"^\s*//\s*effect:(.*)$")
STRING = re.compile(r'(#*)("""|")')


def blank(source):
    """The source with comments and strings turned into spaces, so what's left is code. Code
    inside a string's interpolation counts as part of the string."""
    out = list(source)

    def erase(start, end):
        for i in range(start, min(end, len(out))):
            if out[i] != "\n":
                out[i] = " "

    def string_end(i):
        opening = STRING.match(source, i)
        hashes, quotes = opening.groups()
        i = opening.end()
        while i < len(source):
            if source.startswith(quotes + hashes, i):
                return i + len(quotes + hashes)
            if source.startswith("\\" + hashes, i):
                i += 1 + len(hashes)
                if source.startswith("(", i):
                    i = interpolation_end(i)
                else:
                    i += 1
            else:
                i += 1
        return i

    def interpolation_end(i):
        depth = 0
        while i < len(source):
            if STRING.match(source, i):
                i = string_end(i)
                continue
            depth += {"(": 1, ")": -1}.get(source[i], 0)
            i += 1
            if depth == 0:
                return i
        return i

    i = 0
    while i < len(source):
        if source.startswith("//", i):
            end = source.find("\n", i)
            end = len(source) if end < 0 else end
        elif source.startswith("/*", i):
            end, depth = i + 2, 1
            while depth and end < len(source):
                if source.startswith("/*", end):
                    depth, end = depth + 1, end + 2
                elif source.startswith("*/", end):
                    depth, end = depth - 1, end + 2
                else:
                    end += 1
        elif STRING.match(source, i):
            end = string_end(i)
        else:
            i += 1
            continue
        erase(i, end)
        i = end
    return "".join(out)


def call_end(code, i):
    """Where the call whose arguments start at `i` ends: past its parentheses and any
    trailing closures."""
    while True:
        depth = 0
        while i < len(code):
            depth += {"(": 1, "{": 1, "[": 1, ")": -1, "}": -1, "]": -1}.get(code[i], 0)
            i += 1
            if depth == 0:
                break
        closure = re.compile(r"\s*(\w+:\s*)?(?=\{)").match(code, i)
        if not closure:
            return i
        i = closure.end()


def check(source):
    """(line, message) for every effect without a reason, and every reason without an effect."""
    lines = source.split("\n")
    code = blank(source)
    problems, used = [], set()

    def reason_above(line):
        """The line of the reason in the comment block right above `line`, counting from 0."""
        line -= 1
        while line >= 0 and lines[line].lstrip().startswith("//"):
            if REASON.match(lines[line]):
                return line
            line -= 1
        return None

    covered_at = None  # where an effect would be covered by the reason of the one before it
    for match in EFFECT.finditer(code):
        start = match.end() - len(match.group().lstrip())
        line = code.count("\n", 0, start)
        above = reason_above(line)
        if above is not None:
            used.add(above)
            covered = bool(REASON.match(lines[above]).group(1).strip())
        else:
            covered = covered_at == start
        if not covered:
            problems.append((line + 1, f"`{match['chained'] or match['bare']}` needs a reason, or a better place for its code"))
        end = call_end(code, match.end() - 1)
        following = end + len(code[end:]) - len(code[end:].lstrip())
        covered_at = following if covered else None

    for number, text in enumerate(lines):
        if REASON.match(text) and number not in used:
            problems.append((number + 1, "this `effect:` reason isn't above an effect"))
    return sorted(problems)


def main():
    targets = [Path(arg).resolve() for arg in sys.argv[1:]] or [ROOT / folder for folder in FOLDERS]
    files = [f for target in targets for f in (sorted(target.rglob("*.swift")) if target.is_dir() else [target])]
    count = 0
    for file in files:
        source = file.read_text()
        if not re.search(r"^import SwiftUI$", source, re.MULTILINE):
            continue
        name = file.relative_to(ROOT) if file.is_relative_to(ROOT) else file
        for line, message in check(source):
            print(f"{name}:{line}: error: {message}", file=sys.stderr)
            count += 1
    if count:
        print(
            f"\n{count} problem(s). See the top of scripts/lint-effects.py for what to do instead of an effect,\n"
            "or keep it with a `// effect: why` comment above it.",
            file=sys.stderr)
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
