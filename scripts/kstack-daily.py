"""Compare updated skills without checking out, running or publishing proposals."""
from collections import Counter
from datetime import date
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HOME = Path.home()
STATE = HOME/'.local/state/kstack-daily'
CHECK = HOME/'.local/bin/kstack-check'
DRIVER = HOME/'.local/share/kstack-check/codex-driver.py'
CASES = Path(__file__).resolve().parents[1]/'config/kstack-cases'
MODEL = 'gpt-6.3-astra'


def git(repo, *args):
    return subprocess.check_output(['git', '-C', repo, *args], text=True, stderr=subprocess.PIPE,
                                   timeout=60).strip()


def store(path, text):
    tmp = path.with_suffix('.tmp')
    tmp.write_text(text)
    tmp.replace(path)


def proposals(repo, master):
    previous = STATE/'master'
    if previous.exists():
        base = previous.read_text()
    else:
        history = git(repo, 'rev-list', '--first-parent', '--max-count=2', master).splitlines()
        base = history[-1]
    if base != master:
        if git(repo, 'merge-base', base, master) != base:
            raise ValueError('Inspect the rewritten default branch.')
        yield base, master
    refs = git(repo, 'for-each-ref', '--no-merged='+master, '--format=%(objectname)',
               'refs/kstack/pending/', 'refs/remotes/origin/kstack-sync/')
    for head in sorted(set(refs.splitlines())):
        yield git(repo, 'merge-base', master, head), head


def evaluate(work, base, name, scratch):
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
    elif skill == 'improve-codebase-architecture':
        driver = Path(__file__).with_name('kstack-report-driver.py').resolve()
    command = [CHECK, '--base', base, 'evaluate', name, '--cases', cases, '--model', MODEL, '--driver', driver]
    result = subprocess.run(command, cwd=work, env=dict(os.environ, HOME=str(STATE/'lab')),
                            capture_output=True, text=True)
    if result.returncode and not any(s in result.stderr for s in
                                     ('incorrect answer or trigger', 'no improvement over')):
        return 'incomplete'
    if not covered:
        return 'uncovered'
    return 'held' if result.returncode else 'passed'


def compare(repo, base, head, counts):
    with tempfile.TemporaryDirectory(dir=STATE) as folder:
        scratch = Path(folder)
        work = scratch/'source'
        git(repo, 'clone', '-q', '--no-checkout', '--shared', '--', str(repo), str(work))
        git(work, 'update-ref', '--no-deref', 'HEAD', head)
        plan = subprocess.check_output([CHECK, '--base', base, 'plan'], cwd=work, text=True,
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
            receipt = STATE/'results'/key.hexdigest()
            if receipt.exists():
                continue
            outcome = evaluate(work, base, name, scratch)
            counts[outcome] += 1
            if outcome != 'incomplete':
                store(receipt, json.dumps(dict(base=base, head=head, skill=name, outcome=outcome)))


def flush(repo):
    for path in sorted((STATE/'outbox').glob('*.txt')):
        subprocess.run([HOME/'.local/bin/project-board', 'note', '--project', 'kstack', '--agent', 'agent',
                        path.read_text()], cwd=repo, timeout=45, check=True, capture_output=True)
        path.unlink()


def main(repo):
    os.umask(0o077)
    for name in ('lab','results','outbox'):
        (STATE/name).mkdir(parents=True, exist_ok=True)
    with (STATE/'lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        flush(repo)
        counts = Counter()
        master = git(repo, 'rev-parse', '--verify', 'refs/remotes/origin/master^{commit}')
        try:
            for base, head in proposals(repo, master):
                compare(repo, base, head, counts)
        except (OSError, subprocess.SubprocessError, ValueError):
            counts['incomplete'] += 1
        day = date.today().isoformat()
        status = ', '.join(f'{key} {counts[key]}' for key in ('passed','held','uncovered','incomplete'))
        message = f'Daily kstack comparison {day} at {master[:10]}. {status}. No automatic approval or merge.'
        if counts or not (STATE/'reported').exists() or (STATE/'reported').read_text() != day:
            store(STATE/'outbox'/(day+'.txt'), message)
            flush(repo)
            store(STATE/'reported', day)
        print(message)
        if counts['incomplete']:
            return 1
        store(STATE/'master', master)
        return 0


if __name__ == '__main__':
    try:
        sys.exit(main(Path(sys.argv[1]).resolve()))
    except (OSError, subprocess.SubprocessError, ValueError):
        sys.exit('Daily kstack comparison incomplete. Check the private state and board connection.')
