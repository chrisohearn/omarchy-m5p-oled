#!/usr/bin/env python3
"""Every link and every named file in the repository's Markdown pages exists, headings (#anchors) included."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LINK = re.compile(r'\[[^\]]*\]\(([^)\s]+)\)')
# A path in `code` that starts with one of these folders names a file here. Placeholders and globs are left alone.
NAMED = re.compile(r'`((?:build|docs|linux|macos|manifests|packaging|patches|pins|tests|tools)/[\w./+-]+)`')
FENCE = re.compile(r'^\s*(```|~~~)')


def tracked():
    out = subprocess.run(['git', 'ls-files', '-z'], cwd=ROOT, capture_output=True, check=True).stdout
    return {name for name in out.decode().split('\0') if name and (ROOT / name).exists()}


def anchors(page):
    """The anchors GitHub gives the headings of a page."""
    found, fenced = {}, False
    for line in page.read_text(encoding='utf-8').splitlines():
        if FENCE.match(line):
            fenced = not fenced
        found.update(dict.fromkeys(re.findall(r'<a id="([^"]+)">', line), 1))
        heading = None if fenced else re.match(r'#{1,6}\s+(.*?)\s*#*$', line)
        if heading:
            text = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', heading[1]).lower()
            slug = re.sub(r'[^\w\- ]', '', text).replace(' ', '-')
            count = found.get(slug, 0)
            found[slug] = count + 1
            if count:
                found[f'{slug}-{count}'] = 1
    return found


def problems():
    files = tracked()
    folders = {str(parent) for name in files for parent in Path(name).parents}
    for name in sorted(files):
        if not name.endswith('.md'):
            continue
        page, fenced = ROOT / name, False
        for number, line in enumerate(page.read_text(encoding='utf-8').splitlines(), 1):
            if FENCE.match(line):
                fenced = not fenced
            for target in [] if fenced else LINK.findall(line):
                if re.match(r'[a-z]+:', target):
                    continue
                path, _, anchor = target.partition('#')
                full = (page.parent / path).resolve() if path else page
                if not full.is_relative_to(ROOT) or str(full.relative_to(ROOT)) not in files | folders:
                    yield f'{name}:{number}: no such file: {target}'
                elif anchor and full.suffix == '.md' and anchor not in anchors(full):
                    yield f'{name}:{number}: no such heading: {target}'
            for path in NAMED.findall(line):
                if 'NNNN' not in path and path.rstrip('/') not in files | folders:
                    yield f'{name}:{number}: no such file: {path}'


if __name__ == '__main__':
    found = list(problems())
    print('\n'.join(found + [f'doc links: {len(found)} broken']))
    sys.exit(bool(found))
