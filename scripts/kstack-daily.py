"""Compare updated skills without checking out, running or publishing proposals."""
import argparse
from collections import Counter
from datetime import date
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HOME = Path.home()
STATE = HOME/'.local/state/kstack-daily'
CHECK = HOME/'.local/bin/kstack-check'
DRIVER = HOME/'.local/share/kstack-check/codex-driver.py'
CASES = Path(__file__).resolve().parents[1]/'config/kstack-cases'
MODEL = 'gpt-6.3-astra'


def git(repo, *args):
    return subprocess.check_output(['git', '-C', repo, *args], text=True, stderr=subprocess.PIPE,
                                   timeout=60).strip()


JOURNAL = STATE/'journal.json'
ERRORS = (OSError, subprocess.SubprocessError, ValueError)


def save(state):
    tmp = JOURNAL.with_suffix('.tmp')
    tmp.write_text(json.dumps(state))
    tmp.replace(JOURNAL)


def pin(repo, pair):
    # Keep a queued revision reachable even when a sync branch is replaced.
    for oid in pair:
        git(repo, 'update-ref', '--no-deref', 'refs/kstack-daily/'+oid, oid)


def release(repo, queue):
    keep = {oid for pair in queue for oid in pair}
    refs = git(repo, 'for-each-ref', '--format=%(objectname) %(refname)', 'refs/kstack-daily/')
    for line in refs.splitlines():
        oid, ref = line.split(' ', 1)
        if ref == 'refs/kstack-daily/'+oid and oid not in keep:
            git(repo, 'update-ref', '--no-deref', '-d', ref, oid)


def discover(repo, master, state):
    incomplete = 0
    queue = state['queue']
    try:
        previous = state.get('master')
        if previous and previous != master:
            try:
                previous = git(repo, 'merge-base', previous, master)
            except subprocess.CalledProcessError as error:
                if error.returncode not in (1, 128):
                    raise
                # Missing or unrelated baseline. Report the gap, then resume.
                previous = None
                incomplete += 1
        if not previous:
            previous = git(repo, 'rev-list', '--first-parent', '--max-count=2', master).splitlines()[-1]
        if previous != master and [previous, master] not in queue:
            pin(repo, [previous, master])
            queue.insert(0, [previous, master])
        state['master'] = master
    except ERRORS:
        incomplete += 1
    save(state)
    try:
        refs = git(repo, 'for-each-ref', '--no-merged='+master, '--format=%(objectname)',
                   'refs/kstack/pending/', 'refs/remotes/origin/kstack-sync/')
    except ERRORS:
        return incomplete + 1
    for head in sorted(set(refs.splitlines())):
        try:
            pair = [git(repo, 'merge-base', master, head), head]
            if pair not in queue:
                pin(repo, pair)
                queue.insert(0, pair)
        except ERRORS:
            incomplete += 1
    save(state)
    return incomplete


def valid_cases(skill, path):
    try:
        rows = json.loads(path.read_bytes())
    except (OSError, ValueError):
        return False
    if not isinstance(rows, list):
        return False
    prompts = set()
    positives = 0
    for row in rows:
        if not isinstance(row, dict) or type(row.get('trigger')) is not bool:
            return False
        if not all(isinstance(row.get(key), str) and row[key].strip() for key in ('prompt', 'expected')):
            return False
        prompt = ' '.join(row['prompt'].split())
        calls = re.findall(r'\$([a-z0-9][a-z0-9-]*)', prompt)
        if prompt in prompts or calls != ([skill] if row['trigger'] else []):
            return False
        prompts.add(prompt)
        positives += row['trigger']
    return 2 <= positives < len(rows)


def coverage(repo, master):
    data = json.loads(git(repo, 'show', master+':kstack.json'))
    names = set()
    for group in ('skills', 'optional'):
        if not isinstance(data, dict) or not isinstance(data.get(group), list):
            raise ValueError('Invalid catalogue')
        for entry in data[group]:
            name = entry.get('name') if isinstance(entry, dict) else None
            if not isinstance(name, str) or not re.fullmatch('[a-z0-9][a-z0-9-]*', name) or name in names:
                raise ValueError('Invalid skill name')
            names.add(name)
    if not names:
        raise ValueError('Empty catalogue')
    gaps = sorted(n for n in names if not valid_cases(n, CASES/(n+'.json')))
    return len(names), gaps


def evaluate(work, base, name, scratch, lock):
    if not re.fullmatch(r'skills/[a-z0-9][a-z0-9-]*', name):
        return 'uncovered'
    skill = name.split('/')[1]
    cases = CASES/(skill+'.json')
    driver = DRIVER
    covered = cases.is_file()
    if not covered:
        # Discovery smoke only. This must never qualify a new skill for release.
        cases = scratch/'smoke.json'
        cases.write_text(json.dumps([
            dict(prompt=f'Use ${skill}. Return only the exact name field of its frontmatter. '
                        'Return X when the file is unavailable.', trigger=True, expected=skill),
            dict(prompt='Count the letters in cat. Reply with one digit.', trigger=False, expected='3')]))
    elif not valid_cases(skill, cases):
        return 'uncovered'
    elif skill == 'improve-codebase-architecture':
        driver = Path(__file__).with_name('kstack-report-driver.py').resolve()
    command = [CHECK, '--base', base, 'evaluate', name, '--cases', cases, '--model', MODEL, '--driver', driver]
    limit = max(1, min(600, int(os.environ.get('KSTACK_EVAL_TIMEOUT', '600'))))
    # exec preserves the alarm and lock even if the coordinator is killed.
    arm = 'import os,signal,sys; signal.alarm(int(sys.argv[1])); os.execv(sys.argv[2],sys.argv[2:])'
    guarded = [sys.executable, '-I', '-c', arm, str(limit + 5), *command]
    with subprocess.Popen(guarded, cwd=work, pass_fds=(lock.fileno(),), env=dict(os.environ, HOME=str(STATE/'lab')),
                          stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                          start_new_session=True, text=True) as result:
        try:
            _, errors = result.communicate(timeout=limit)
        except BaseException:
            # The outer updater can terminate us before the comparison times out.
            try:
                os.killpg(result.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            result.wait()
            raise
    if result.returncode and not any(s in errors for s in
                                     ('incorrect answer or trigger', 'no improvement over')):
        return 'incomplete'
    if not covered:
        return 'uncovered'
    return 'held' if result.returncode else 'passed'


def compare(repo, base, head, state, deadline, lock, attempted):
    incomplete = 0
    with tempfile.TemporaryDirectory(dir=STATE, prefix='comparison-') as folder:
        scratch = Path(folder)
        work = scratch/'source'
        git(repo, 'clone', '-q', '--no-checkout', '--shared', '--', str(repo), str(work))
        git(work, 'update-ref', '--no-deref', 'HEAD', head)
        plan = subprocess.check_output([CHECK, '--base', base, 'plan'], cwd=work, text=True, timeout=60,
                                       env=dict(os.environ, HOME=str(STATE/'lab')), stderr=subprocess.PIPE)
        for line in plan.splitlines():
            if not line.startswith('Required: evaluate '):
                continue
            name = line.removeprefix('Required: evaluate ')
            # A failed push can recreate the same proposal with a new commit ID every day.
            trees = [git(work, 'ls-tree', rev, '--', ':(literal)'+name) for rev in (base, head)]
            key = hashlib.sha256(json.dumps([name, trees, MODEL]).encode())
            for source in [CHECK, DRIVER, Path(__file__), Path(__file__).with_name('kstack-report-driver.py'),
                           CASES/(Path(name).name+'.json')]:
                if source.is_file():
                    key.update(hashlib.sha256(source.read_bytes()).digest())
            receipt = key.hexdigest()
            if receipt in state['results'] or receipt in attempted:
                continue
            if time.monotonic() >= deadline:
                return incomplete + 1
            attempted.add(receipt)
            try:
                outcome = evaluate(work, base, name, scratch, lock)
            except ERRORS:
                outcome = 'incomplete'
            if outcome == 'incomplete':
                attempts = state['retries'].get(receipt, 0) + 1
                if attempts < 3:
                    state['retries'][receipt] = attempts
                    incomplete += 1
                    save(state)
                    continue
                outcome = 'manual'
            state['retries'].pop(receipt, None)
            state['results'][receipt] = dict(base=base, head=head, skill=name, outcome=outcome)
            state['unreported'][outcome] += 1
            save(state)
    return incomplete


def flush(repo, state):
    while state['outbox']:
        subprocess.run([HOME/'.local/bin/project-board', 'note', '--project', 'kstack', '--agent', 'agent',
                        state['outbox'][0]], cwd=repo, timeout=45, check=True, capture_output=True)
        state['outbox'].pop(0)
        save(state)


def main(repo, retry_manual=False):
    os.umask(0o077)
    (STATE/'lab').mkdir(parents=True, exist_ok=True)
    with (STATE/'lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for stale in STATE.glob('comparison-*'):
            if stale.is_dir() and not stale.is_symlink():
                shutil.rmtree(stale)
        deadline = time.monotonic() + 48 * 60
        state = json.loads(JOURNAL.read_text()) if JOURNAL.exists() else dict(queue=[], results={}, outbox=[])
        counts = state['unreported'] = Counter(state.get('unreported', {}))
        master = git(repo, 'rev-parse', '--verify', 'refs/remotes/origin/master^{commit}')
        _, gaps = coverage(repo, master)
        state.setdefault('retries', {})
        if retry_manual:
            for key, item in list(state['results'].items()):
                if item['outcome'] != 'manual':
                    continue
                pair = [item['base'], item['head']]
                pin(repo, pair)
                if pair not in state['queue']:
                    state['queue'].append(pair)
                del state['results'][key]
            save(state)
        attempted = set()
        incomplete = discover(repo, master, state)
        for pair in state['queue'].copy():
            if time.monotonic() >= deadline:
                incomplete += 1
                continue
            try:
                failed = compare(repo, *pair, state, deadline, lock, attempted)
            except ERRORS:
                failed = 1
            state['queue'].remove(pair)
            if failed:
                incomplete += failed
                state['queue'].append(pair)
            save(state)
        held_refs = [[row['base'], row['head']] for row in state['results'].values()
                     if row['outcome'] == 'manual']
        manual = len(held_refs)
        day = date.today().isoformat()
        status = ', '.join(f'{key} {counts[key]}' for key in ('passed','held','uncovered'))
        message = (f'Daily kstack comparison {day} at {master[:10]}. {status}, incomplete {incomplete}, '
                   f'manual {manual}, case gaps {len(gaps)}. '
                   'No automatic approval or merge.')
        if counts or incomplete or state.get('reported') != day or state.get('gaps', []) != gaps:
            state['gaps'] = gaps
            state['outbox'].append(message)
            state['unreported'] = {}
            state['reported'] = day
            save(state)
        flush(repo, state)
        release(repo, state['queue'] + held_refs)
        print(message)
        return int(bool(incomplete or manual or gaps))


def terminate(signum, frame):
    raise SystemExit(128 + signum)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('repo', type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check-cases', action='store_true', help='Check catalogue coverage offline and exit.')
    mode.add_argument('--retry-manual', action='store_true', help='Requeue manual comparisons before running.')
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, terminate)
    try:
        repo = args.repo.resolve()
        if args.check_cases:
            total, gaps = coverage(repo, git(repo, 'rev-parse', '--verify', 'refs/remotes/origin/master^{commit}'))
            print(f'{total-len(gaps)}/{total} skills have dedicated cases.')
            for name in gaps:
                print('Missing or invalid:', name)
            sys.exit(int(bool(gaps)))
        sys.exit(main(repo, args.retry_manual))
    except (OSError, subprocess.SubprocessError, ValueError):
        sys.exit('Daily kstack comparison incomplete. Check the private state and board connection.')
