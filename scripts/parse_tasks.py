#!/usr/bin/env python3
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TASKS_FILE = ROOT / 'TASKS.md'

MILESTONE_RE = re.compile(r'^## Milestone\s+(\d+)\s*$')
TASK_RE = re.compile(r'^- \[(?P<done>[ xX])\] \*\*(?P<task_id>TASK-[A-Z0-9-]+)\*\* (?P<title>.+)$')


def parse_tasks(text: str):
    milestones = []
    current = None
    for raw_line in text.splitlines():
        line = raw_line.rstrip()
        m = MILESTONE_RE.match(line)
        if m:
            current = {
                'id': f"M{m.group(1)}",
                'title': f"Milestone {m.group(1)}",
                'tasks': [],
            }
            milestones.append(current)
            continue
        t = TASK_RE.match(line)
        if t and current is not None:
            current['tasks'].append({
                'id': t.group('task_id'),
                'title': t.group('title').strip(),
                'done': t.group('done').lower() == 'x',
            })
    return {'milestones': milestones}


def main():
    data = parse_tasks(TASKS_FILE.read_text())
    print(json.dumps(data, indent=2))


if __name__ == '__main__':
    main()
