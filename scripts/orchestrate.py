#!/usr/bin/env python3
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / 'workflow'
STATE_FILE = WORKFLOW / 'state.json'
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
            current = {'id': f"M{m.group(1)}", 'heading': line, 'tasks': []}
            milestones.append(current)
            continue
        t = TASK_RE.match(line)
        if t and current is not None:
            current['tasks'].append({
                'id': t.group('task_id'),
                'title': t.group('title').strip(),
                'done': t.group('done').lower() == 'x',
            })
    return milestones


def load_state():
    if not STATE_FILE.exists():
        return {
            'current_milestone': None,
            'status': 'IDLE',
            'iteration_count': 0,
            'max_iterations': 3,
            'selected_tasks': [],
            'completed_milestones': [],
            'blocked_milestones': [],
        }
    return json.loads(STATE_FILE.read_text())


def save_state(state):
    STATE_FILE.write_text(json.dumps(state, indent=2) + '\n')


def choose_next_milestone(milestones, state):
    completed = set(state.get('completed_milestones', []))
    blocked = set(state.get('blocked_milestones', []))
    for milestone in milestones:
        if milestone['id'] in completed or milestone['id'] in blocked:
            continue
        remaining = [t for t in milestone['tasks'] if not t['done']]
        if remaining:
            return milestone, remaining
    return None, []


def write_selection(milestone, tasks):
    path = WORKFLOW / f"milestone-{milestone['id']}.selection.md"
    lines = [
        f"# Milestone {milestone['id']} Selection",
        '',
        f"Selected milestone: {milestone['id']}",
        '',
        '## Selected tasks',
        '',
    ]
    for task in tasks:
        lines.append(f"- {task['id']}: {task['title']}")
    lines += [
        '',
        '## Rationale',
        '',
        '- First incomplete eligible milestone in TASKS.md order.',
        '- Tasks remain bounded to the current milestone for deterministic execution.',
    ]
    path.write_text('\n'.join(lines) + '\n')
    return path


def bootstrap_plan(milestone, tasks):
    path = WORKFLOW / f"milestone-{milestone['id']}.plan.md"
    if path.exists():
        return path
    lines = [
        f"# Milestone {milestone['id']} Plan",
        '',
        '## Scope',
        '',
    ]
    for task in tasks:
        lines.append(f"- {task['id']}: {task['title']}")
    lines += [
        '',
        '## Implementation steps',
        '',
        '- Replace this bootstrap plan with planner-agent output.',
        '',
        '## Tests',
        '',
        '- Define milestone-specific checks.',
        '',
        '## Risks',
        '',
        '- Fill in before implementation.',
        '',
        '## Non-goals',
        '',
        '- Work outside selected tasks.',
    ]
    path.write_text('\n'.join(lines) + '\n')
    return path


def ensure_feedback_template(milestone_id):
    path = WORKFLOW / f"milestone-{milestone_id}.feedback.md"
    if not path.exists():
        template = (WORKFLOW / 'feedback-template.md').read_text()
        template = template.replace('{{MILESTONE_ID}}', milestone_id).replace('{{ITERATION}}', '1')
        path.write_text(template)
    return path


def mark_done_in_tasks(milestone_id):
    text = TASKS_FILE.read_text()
    current = None
    out = []
    for raw_line in text.splitlines():
        line = raw_line
        m = MILESTONE_RE.match(line)
        if m:
            current = f"M{m.group(1)}"
            out.append(line)
            continue
        t = TASK_RE.match(line)
        if t and current == milestone_id:
            line = re.sub(r'^- \[[ xX]\]', '- [x]', line)
        out.append(line)
    TASKS_FILE.write_text('\n'.join(out) + '\n')


def command_status():
    state = load_state()
    milestones = parse_tasks(TASKS_FILE.read_text())
    print(json.dumps({'state': state, 'milestones': milestones}, indent=2))


def command_select():
    state = load_state()
    milestones = parse_tasks(TASKS_FILE.read_text())
    milestone, tasks = choose_next_milestone(milestones, state)
    if not milestone:
        state['status'] = 'COMPLETE'
        save_state(state)
        print('All milestones complete or blocked.')
        return
    state['current_milestone'] = milestone['id']
    state['status'] = 'PLAN'
    state['iteration_count'] = 0
    state['selected_tasks'] = [t['id'] for t in tasks]
    save_state(state)
    write_selection(milestone, tasks)
    bootstrap_plan(milestone, tasks)
    ensure_feedback_template(milestone['id'])
    print(f"Selected {milestone['id']} with {len(tasks)} task(s).")


def command_advance(result):
    state = load_state()
    milestone_id = state.get('current_milestone')
    if not milestone_id:
        raise SystemExit('No active milestone. Run select first.')

    if result == 'plan_done':
        state['status'] = 'IMPLEMENT'
    elif result == 'implemented':
        state['status'] = 'REVIEW'
    elif result == 'changes_requested':
        state['iteration_count'] += 1
        if state['iteration_count'] >= state.get('max_iterations', 3):
            state['status'] = 'ESCALATE'
            state.setdefault('blocked_milestones', []).append(milestone_id)
        else:
            state['status'] = 'REMEDIATE'
    elif result in ('approved', 'approved_with_minor_notes'):
        state['status'] = 'DONE'
        if milestone_id not in state.setdefault('completed_milestones', []):
            state['completed_milestones'].append(milestone_id)
        mark_done_in_tasks(milestone_id)
        done_file = WORKFLOW / f"milestone-{milestone_id}.done.md"
        done_file.write_text(f"# Milestone {milestone_id} Done\n\nApproved by review loop.\n")
        state['current_milestone'] = None
        state['selected_tasks'] = []
        state['iteration_count'] = 0
    else:
        raise SystemExit(f'Unsupported result: {result}')
    save_state(state)
    print(json.dumps(state, indent=2))


def main():
    parser = argparse.ArgumentParser(description='Milestone orchestrator bootstrap')
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('status')
    sub.add_parser('select')
    adv = sub.add_parser('advance')
    adv.add_argument('result', choices=['plan_done', 'implemented', 'changes_requested', 'approved', 'approved_with_minor_notes'])
    args = parser.parse_args()

    if args.command == 'status':
        command_status()
    elif args.command == 'select':
        command_select()
    elif args.command == 'advance':
        command_advance(args.result)


if __name__ == '__main__':
    main()
