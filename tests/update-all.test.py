#!/usr/bin/env python3
"""Exercise the updater with local command doubles, without updating the host."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent.parent


class UpdateAllTest(unittest.TestCase):
    def test_unattended_upgrade_and_devin_failure_do_not_stop_later_updates(self):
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
      [ "${CI:-}" = 1 ] || { echo 'prompt would wait'; exit 2; }
      if read -r answer; then echo 'unexpected input'; exit 3; fi
      echo 'opencode noninteractive'
    fi ;;
  devin) [ "$1" = update ] && { echo 'authentication failed'; exit 1; } ;;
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
                            'treehouse', 'omp', 'devin', 'opencode', 'droid', 'hermes',
                            't3', 'uv', 'herdr', 'npx', 'gh', 'claude', 'codex', 'pi',
                            'quota-axi', 'rex'):
                (bindir / command).symlink_to(stub)
            env = dict(os.environ, HOME=str(home), FM_HOME=str(home / 'firstmate'),
                       PATH=f'{bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
            subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh')], env=env, check=True,
                           timeout=20, input='y\n', text=True)
            log = (home / 'firstmate/data/deck/update-all.log').read_text()
            self.assertIn('opencode noninteractive', log)
            self.assertIn('devin update failed; check Devin authentication', log)
            self.assertIn('droid reached', log)
            self.assertNotIn('prompt would wait', log)
            self.assertIn('t3 noninteractive', log)
            self.assertNotIn('t3 prompt answered', log)
            self.assertNotIn('t3 service restart requested', log)
            self.assertIn('t3=0.1.14', log)
            self.assertIn('rex=1.0.0', log)
            self.assertNotIn('rex server autostart', log)


if __name__ == '__main__':
    unittest.main()
