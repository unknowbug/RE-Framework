#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""rebuild_index.py — rebuild a layered knowledge INDEX.md from entry front-matter (spec §6).

INDEX is a view; entries are the source of truth. Scans ONE directory level (no recursion)
for *.md entries with YAML front-matter (title/status, optional one-liner `summary`), and
writes `<dir>/INDEX.md` rows: `- [<title>](<file>) — <status> — <summary>`.

Usage:
  python scripts/rebuild_index.py <dir>            # rebuild <dir>/INDEX.md
  python scripts/rebuild_index.py <dir> --dry-run  # print only
Exit: 0 ok; 2 usage/IO.
"""
import os
import re
import sys

FM = re.compile(r'^---\s*\n(.*?)\n---\s*\n', re.S)


def field(fm, key, default=''):
    m = re.search(r'^\s*' + re.escape(key) + r':\s*(.*)$', fm, re.M)
    if not m:
        return default
    v = m.group(1).strip().strip('"').strip("'")
    return v


def scan(directory):
    rows = []
    for name in sorted(os.listdir(directory)):
        if not name.endswith('.md') or name == 'INDEX.md' or name.startswith('.'):
            continue
        path = os.path.join(directory, name)
        if not os.path.isfile(path):
            continue
        try:
            text = open(path, encoding='utf-8').read()
        except Exception:
            continue
        m = FM.match(text)
        if not m:
            continue
        fm = m.group(1)
        title = field(fm, 'title') or name[:-3]
        status = field(fm, 'status')
        summary = field(fm, 'summary')
        rows.append((name, title, status, summary))
    return rows


def render(directory, rows):
    head = f'# INDEX — {os.path.basename(os.path.abspath(directory))}\n\n'
    if not rows:
        return head + '（本层暂无条目）\n'
    lines = []
    for name, title, status, summary in rows:
        tail = f' — {status}' if status else ''
        one = f' — {summary}' if summary else ''
        lines.append(f'- [{title}]({name}){tail}{one}')
    return head + '\n'.join(lines) + '\n'


def main(argv):
    if len(argv) < 2:
        print('usage: rebuild_index.py <dir> [--dry-run]', file=sys.stderr)
        return 2
    directory = os.path.abspath(argv[1])
    dry = '--dry-run' in argv[2:]
    if not os.path.isdir(directory):
        print(f'not a directory: {directory}', file=sys.stderr)
        return 2
    rows = scan(directory)
    out = render(directory, rows)
    if dry:
        sys.stdout.write(out)
        return 0
    with open(os.path.join(directory, 'INDEX.md'), 'w', encoding='utf-8') as fh:
        fh.write(out)
    print(f'rebuilt {os.path.join(directory, "INDEX.md")} ({len(rows)} entries)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
