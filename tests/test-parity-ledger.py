#!/usr/bin/env python3
"""Verify docs/parity.md covers all #76 sections, 60 child issues, cells, and relative links."""

from pathlib import Path
import re
import sys

REQUIRED_SECTIONS = [
    "## Display",
    "## GPU and media",
    "## Audio",
    "## Input",
    "## Power",
    "## Connectivity and platform",
]
EXPECTED_ISSUES = {2} | set(range(17, 76))


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    docs_dir = repo_root / "docs"
    parity_path = docs_dir / "parity.md"
    text = parity_path.read_text(encoding="utf-8")
    lines = text.splitlines()

    errors: list[str] = []

    for heading in REQUIRED_SECTIONS:
        if heading not in lines:
            errors.append(f"missing required heading: {heading}")

    section = None
    seen_issues: set[int] = set()
    main_sections = set(REQUIRED_SECTIONS)

    for lineno, raw in enumerate(lines, start=1):
        line = raw.strip()
        if line.startswith("## "):
            section = line
            continue
        if not (line.startswith("|") and line.endswith("|")):
            continue
        cells = [c.strip() for c in line.strip("|").split("|")]
        if all(re.fullmatch(r":?-+:?", c) for c in cells):
            continue
        if cells[0] in ("Issue", "Item"):
            continue
        if len(cells) < 3:
            errors.append(f"line {lineno}: malformed table row: {line}")
            continue
        if section in main_sections:
            if len(cells) != 5:
                errors.append(f"line {lineno}: expected 5 columns in {section}, got {len(cells)}")
                continue
            issue_cell, feature, status, evidence, doc_cell = cells
            if not feature or not status or not evidence or not doc_cell:
                errors.append(f"line {lineno}: empty required cell in {section}")
            m = re.fullmatch(r"#(\d+)", issue_cell)
            if m:
                num = int(m.group(1))
                if num in seen_issues:
                    errors.append(f"line {lineno}: duplicate child issue #{num}")
                seen_issues.add(num)
            elif issue_cell != "—":
                errors.append(f"line {lineno}: unexpected issue cell {issue_cell!r}")
        else:
            if any(not c for c in cells):
                errors.append(f"line {lineno}: empty cell in table under {section}")

    missing = sorted(EXPECTED_ISSUES - seen_issues)
    extra = sorted(seen_issues - EXPECTED_ISSUES)
    if missing:
        errors.append(f"missing child issues: {missing}")
    if extra:
        errors.append(f"unexpected child issues: {extra}")

    link_count = 0
    for lineno, raw in enumerate(lines, start=1):
        for target in re.findall(r"\[[^\]]+\]\(([^)]+)\)", raw):
            if target.startswith(("http://", "https://", "#")):
                continue
            rel = target.split("#", 1)[0]
            resolved = (docs_dir / rel).resolve()
            if not resolved.is_relative_to(repo_root) or not resolved.is_file():
                errors.append(f"line {lineno}: broken relative link target {target!r}")
            link_count += 1

    if errors:
        for err in errors:
            print(f"FAIL {err}", file=sys.stderr)
        return 1

    print(f"parity-ledger: ok ({len(seen_issues)}/{len(EXPECTED_ISSUES)} child issues, {link_count} links verified)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
