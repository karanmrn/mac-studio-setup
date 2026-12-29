#!/usr/bin/env python3
"""Exercise the updater with local command doubles, without updating the host."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parent.parent
WRAPPER = ROOT / 'scripts/noninteractive-upgrade.py'


class UpdateAllTest(unittest.TestCase):
    def test_unattended_updaters_get_no_input_and_later_updates_still_run(self):
        # Pending terminal input simulates an interactive run that could answer a prompt.
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            bindir = home / '.local/bin'
            bindir.mkdir(parents=True)
            stub = bindir / 'stub'
            stub.write_text('''#!/bin/bash
case "$(basename "$0")" in
  npm) echo '{"dependencies":{}}' ;;
  opencode)
    if [ "$1" = upgrade ]; then
      [ "$*" = 'upgrade --method curl' ] || { echo 'prompt would wait'; exit 2; }
      if read -r answer; then echo 'unexpected input'; exit 3; fi
      echo 'opencode noninteractive'
    fi ;;
  devin)
    if [ "$1" = update ]; then
      # The real devin update exits 130 with no output when stdin is not a terminal.
      [ -t 0 ] || exit 130
      if read -r answer; then echo 'devin prompt answered'; exit 3; fi
      echo 'devin updated'
    fi ;;
  grok)
    if [ "$1" = update ]; then
      echo 'Error: GCS channel pointer fetch failed: HTTP 404 Not Found: <Code>NoSuchKey</Code>'
      echo 'Error: Update failed: [unauthenticated] Error'
      exit 1
    fi ;;
  cursor-agent)
    [ "$1" = update ] && { echo 'Error: Update failed: [unauthenticated] Error'; exit 1; } ;;
  treehouse)
    [ "$1" = update ] && { echo 'checking for updates: GitHub API returned status 403'; exit 1; } ;;
  droid) echo 'droid reached' ;;
  t3)
    if [ "$1" = update ]; then
      for arg in "$@"; do
        case "$arg" in --yes|-y) echo 't3 service restart requested'; exit 4 ;; esac
      done
      if read -r answer; then echo 't3 prompt answered'; exit 3; fi
      echo 't3 noninteractive'
    elif [ "$1" = --version ]; then
      echo 't3 v0.1.14-nightly.20261205.5748'
    fi ;;
  rex)
    if [ "$1" = version ]; then
      [ "${2:-}" = --autostart=false ] || { echo 'rex server autostart'; exit 5; }
      echo 'rex 1.0.0'
    fi ;;
esac
exit 0
''')
            stub.chmod(0o755)
            for command in ('brew', 'npm', 'grok', 'cursor-agent', 'no-mistakes', 'vp',
                            'treehouse', 'omp', 'devin', 'droid', 'hermes',
                            't3', 'uv', 'herdr', 'npx', 'gh', 'claude', 'codex', 'pi',
                            'quota-axi', 'rex'):
                (bindir / command).symlink_to(stub)
            # The opencode installer puts its binary in ~/.opencode/bin.
            (home / '.opencode/bin').mkdir(parents=True)
            (home / '.opencode/bin/opencode').symlink_to(stub)
            env = dict(os.environ, HOME=str(home), FM_HOME=str(home / 'firstmate'),
                       KSTACK_REPO=str(home / 'no-kstack'), HOMEBREW_PREFIX=str(home / 'brew'),
                       PATH=f'{bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
            subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh')], env=env, check=True,
                           timeout=20, input='y\n', text=True)
            log = (home / 'firstmate/data/deck/update-all.log').read_text()
            self.assertIn('opencode noninteractive', log)
            self.assertIn('devin updated', log)
            self.assertNotIn('devin prompt answered', log)
            self.assertIn('grok: needs sign-in: grok login', log)
            self.assertNotIn('NoSuchKey', log)
            self.assertIn('cursor-agent: needs sign-in: cursor-agent login', log)
            self.assertNotIn('[unauthenticated]', log)
            self.assertIn('treehouse: GitHub API refused the release check (403, likely a rate '
                          'limit); retry later', log)
            self.assertIn('droid reached', log)
            self.assertNotIn('prompt would wait', log)
            self.assertIn('t3 noninteractive', log)
            self.assertNotIn('t3 prompt answered', log)
            self.assertNotIn('t3 service restart requested', log)
            self.assertIn('t3=0.1.14', log)
            self.assertIn('rex=1.0.0', log)
            self.assertNotIn('rex server autostart', log)


    def test_npm_install_scripts_are_allowed_only_for_tools_that_need_them(self):
        # npm 12 blocks install scripts. Grok and zvec-grep unpack their binary in one.
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            bindir = home / '.local/bin'
            bindir.mkdir(parents=True)
            stub = bindir / 'stub'
            stub.write_text('''#!/bin/bash
case "$(basename "$0") ${1:-}" in
  'npm ls') echo '{"dependencies":{"@xai-official/grok":{},"other":{}}}' ;;
  'npm install') echo "npm $3 allow=${npm_config_allow_scripts:-none}" >> "$HOME/calls" ;;
  'grok update') echo "grok update allow=${npm_config_allow_scripts:-none}" >> "$HOME/calls" ;;
esac
exit 0
''')
            stub.chmod(0o755)
            for command in ('npm', 'grok'):
                (bindir / command).symlink_to(stub)
            env = dict(os.environ, HOME=str(home), FM_HOME=str(home / 'firstmate'),
                       KSTACK_REPO=str(home / 'no-kstack'), HOMEBREW_PREFIX=str(home / 'brew'),
                       PATH=f'{bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
            env.pop('npm_config_allow_scripts', None)
            subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh')], env=env, check=True,
                           timeout=20)
            allowed = 'allow=@xai-official/grok,@zvec/zvec-grep'
            self.assertEqual((home / 'calls').read_text().splitlines(), [
                f'npm @xai-official/grok@latest {allowed}',
                f'npm other@latest {allowed}',
                f'grok update {allowed}'])

    def test_stalled_updater_times_out_and_later_updates_still_run(self):
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            bindir = home / '.local/bin'
            bindir.mkdir(parents=True)
            stub = bindir / 'stub'
            stub.write_text('''#!/bin/bash
case "$(basename "$0")" in
  npm) echo '{"dependencies":{}}' ;;
  omp)
    # A child process keeps the output pipe open, like a stalled download.
    sleep 60 &
    sleep 60 ;;
  droid) echo 'droid reached' ;;
esac
exit 0
''')
            stub.chmod(0o755)
            for command in ('npm', 'omp', 'droid'):
                (bindir / command).symlink_to(stub)
            env = dict(os.environ, HOME=str(home), FM_HOME=str(home / 'firstmate'),
                       UPDATE_ALL_TIMEOUT='1', KSTACK_REPO=str(home / 'no-kstack'),
                       HOMEBREW_PREFIX=str(home / 'brew'),
                       PATH=f'{bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
            started = time.monotonic()
            subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh')], env=env, check=True,
                           timeout=30)
            self.assertLess(time.monotonic() - started, 20)
            log = (home / 'firstmate/data/deck/update-all.log').read_text()
            self.assertIn('omp: timed out after 1 seconds; updater stopped', log)
            self.assertIn('droid reached', log)


KSTACK_STUB = """import sys
print('Matt Pocock: 2 updated, 1 new')
print('version {version} args ' + ' '.join(sys.argv[1:]))
print('Overrides: added 1, removed 0.')
print('  + some-skill')
sys.exit({status})
"""


def git(*args, cwd=None):
    subprocess.run(['git', *args], cwd=cwd, check=True, capture_output=True, text=True,
                   env=dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@t',
                            GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@t'))


class KstackSyncTest(unittest.TestCase):
    """The kstack step fast-forwards a clean checkout and runs its sync."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.home = Path(self.temp.name)
        self.origin = self.home / 'origin.git'
        self.seed = self.home / 'seed'
        git('init', '-q', '--bare', '-b', 'master', str(self.origin))
        git('clone', '-q', str(self.origin), str(self.seed))
        git('checkout', '-q', '-b', 'master', cwd=self.seed)
        self.publish(version=1, status=0)
        self.bindir = self.home / '.local/bin'
        self.bindir.mkdir(parents=True)
        stub = self.bindir / 'stub'
        stub.write_text('#!/bin/bash\n[ "$(basename "$0")" = npm ] && echo \'{}\'\n'
                        '[ "$(basename "$0")" = droid ] && echo \'droid reached\'\nexit 0\n')
        stub.chmod(0o755)
        for command in ('npm', 'droid'):
            (self.bindir / command).symlink_to(stub)
        self.checkout = self.home / 'firstmate/projects/kstack'

    def tearDown(self):
        self.temp.cleanup()

    def publish(self, version, status):
        script = self.seed / 'scripts/kstack.py'
        script.parent.mkdir(exist_ok=True)
        script.write_text(KSTACK_STUB.format(version=version, status=status))
        (self.seed / 'kstack.json').write_text('{"skills":[{"name":"implement"}],"optional":[]}')
        git('add', '-A', cwd=self.seed)
        git('commit', '-q', '-m', f'v{version}', cwd=self.seed)
        git('push', '-q', 'origin', 'master', cwd=self.seed)

    def run_update(self, *args):
        env = dict(os.environ, HOME=str(self.home), FM_HOME=str(self.home / 'firstmate'),
                   KSTACK_REPO=str(self.origin), HOMEBREW_PREFIX=str(self.home / 'brew'),
                   PATH=f'{self.bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
        result = subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh'), *args], env=env,
                                check=True, timeout=60, capture_output=True, text=True)
        log = self.home / 'firstmate/data/deck/update-all.log'
        return result.stdout, log.read_text() if log.exists() else ''

    def test_missing_checkout_is_cloned_and_synced(self):
        _, log = self.run_update()
        self.assertTrue((self.checkout / '.git').is_dir())
        self.assertIn('--- kstack', log)
        self.assertIn('Matt Pocock: 2 updated, 1 new', log)
        self.assertIn('version 1 args sync\n', log)
        self.assertIn('Overrides: added 1, removed 0.', log)
        self.assertNotIn('  + some-skill', log)
        self.assertIn('droid reached', log)

    def test_opted_in_comparison_runs_after_sync_only_on_real_updates(self):
        marker = self.home / '.config/kstack/daily-evaluations'
        marker.parent.mkdir(parents=True)
        marker.touch()
        board = self.bindir / 'project-board'
        board.write_text('#!/bin/sh\necho "$*" >> "$HOME/notifications"\n')
        board.chmod(0o700)
        _, log = self.run_update()
        self.assertLess(log.index('version 1 args sync'), log.index('Daily kstack comparison'))
        notices = self.home / 'notifications'
        self.assertIn('--project kstack', notices.read_text())
        self.assertIn('case gaps 0', notices.read_text())
        notices.unlink()
        self.run_update('--dry-run')
        self.assertFalse(notices.exists())

    def test_clean_checkout_fast_forwards_before_sync(self):
        git('clone', '-q', str(self.origin), str(self.checkout))
        self.publish(version=2, status=0)
        _, log = self.run_update()
        self.assertIn('version 2 args sync\n', log)
        self.assertNotIn('kstack sync failed', log)

    def test_dirty_checkout_is_left_untouched_and_update_continues(self):
        git('clone', '-q', str(self.origin), str(self.checkout))
        (self.checkout / 'scratch.txt').write_text('local work')
        self.publish(version=2, status=0)
        _, log = self.run_update()
        self.assertIn('kstack sync failed: checkout has local changes; left untouched', log)
        self.assertNotIn('Matt Pocock', log)
        self.assertIn('version 1', (self.checkout / 'scripts/kstack.py').read_text())
        self.assertIn('droid reached', log)

    def test_checkout_on_another_branch_is_left_untouched(self):
        git('clone', '-q', str(self.origin), str(self.checkout))
        git('checkout', '-q', '-b', 'topic', cwd=self.checkout)
        _, log = self.run_update()
        self.assertIn('kstack sync failed: checkout is on topic, not master; left untouched', log)
        self.assertNotIn('Matt Pocock', log)

    def test_sync_failure_prints_one_line_and_update_continues(self):
        self.publish(version=1, status=1)
        _, log = self.run_update()
        self.assertIn('Matt Pocock: 2 updated, 1 new', log)
        self.assertIn('kstack sync: update failed (exit 1)', log)
        self.assertIn('droid reached', log)
        self.assertIn('===== done', log)

    def test_dry_run_passes_dry_run_through_and_changes_nothing(self):
        git('clone', '-q', str(self.origin), str(self.checkout))
        self.publish(version=2, status=0)
        stdout, log = self.run_update('--dry-run')
        self.assertEqual(log, '')
        self.assertIn('kstack: fast-forward the kstack checkout', stdout)
        self.assertIn('Matt Pocock: 2 updated, 1 new', stdout)
        # The dry run reads the checkout as it is and does not fetch.
        self.assertIn('version 1 args sync --dry-run\n', stdout)
        self.assertNotIn('droid reached', stdout)

    def test_dry_run_without_checkout_clones_nothing(self):
        stdout, log = self.run_update('--dry-run')
        self.assertEqual(log, '')
        self.assertIn('kstack sync: no checkout; a real run clones', stdout)
        self.assertFalse(self.checkout.exists())


class NoninteractiveUpgradeTest(unittest.TestCase):
    def run_wrapper(self, *args):
        return subprocess.run([sys.executable, str(WRAPPER), *args], capture_output=True,
                              text=True, timeout=30, input='y\n')

    def test_pipe_mode_gives_no_input(self):
        result = self.run_wrapper('--', 'bash', '-c',
                                  'if read -r a; then echo "got $a"; else echo no-input; fi')
        self.assertEqual(result.stdout.strip(), 'no-input')

    def test_pty_mode_gives_a_terminal_that_only_sends_end_of_file(self):
        result = self.run_wrapper('--pty', '--', 'bash', '-c',
                                  '[ -t 0 ] && echo tty; if read -r a; then echo "got $a"; '
                                  'else echo no-input; fi')
        self.assertEqual(result.stdout.split(), ['tty', 'no-input'])

    def test_pty_mode_times_out_on_a_prompt_that_ignores_end_of_file(self):
        result = self.run_wrapper('--pty', '--timeout', '1', '--name', 'stuck', '--', 'bash', '-c',
                                  'trap "" INT; while true; do read -r a; done')
        self.assertEqual(result.returncode, 124)
        self.assertIn('stuck: timed out after 1 seconds', result.stdout)

    def test_failure_reports_exit_status(self):
        result = self.run_wrapper('--name', 'tool', '--', 'bash', '-c', 'echo boom; exit 7')
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stdout.splitlines(), ['boom', 'tool: update failed (exit 7)'])

    def test_login_hint_replaces_auth_error_dump(self):
        result = self.run_wrapper('--name', 'grok', '--login-hint', 'grok login', '--', 'bash', '-c',
                                  'echo "HTTP 401 Unauthorized"; echo "stack trace"; exit 1')
        self.assertEqual(result.stdout, 'grok: needs sign-in: grok login\n')

    def test_github_rate_limit_replaces_stack_trace(self):
        result = self.run_wrapper('--name', 't3', '--', 'bash', '-c',
                                  'echo "ERROR CliUpdateError"; echo "  at frame"; '
                                  'echo "(403 GET https://api.github.com/repos/x/y/releases)"; '
                                  'exit 1')
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, 't3: GitHub API refused the release check (403, likely '
                                        'a rate limit); retry later\n')


if __name__ == '__main__':
    unittest.main()
