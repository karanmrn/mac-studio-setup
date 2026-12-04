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
esac
exit 0
''')
            stub.chmod(0o755)
            for command in ('brew', 'npm', 'grok', 'cursor-agent', 'no-mistakes', 'vp',
                            'treehouse', 'omp', 'devin', 'opencode', 'droid', 'hermes',
                            't3', 'uv', 'herdr', 'npx', 'gh', 'claude', 'codex', 'pi',
                            'quota-axi'):
                (bindir / command).symlink_to(stub)
            env = dict(os.environ, HOME=str(home), FM_HOME=str(home / 'firstmate'),
                       PATH=f'{bindir}:/usr/bin:/bin:/usr/sbin:/sbin')
            subprocess.run(['bash', str(ROOT / 'scripts/update-all.sh')], env=env, check=True,
                           timeout=20)
            log = (home / 'firstmate/data/deck/update-all.log').read_text()
            self.assertIn('opencode noninteractive', log)
            self.assertIn('devin update failed; check Devin authentication', log)
            self.assertIn('droid reached', log)
            self.assertNotIn('prompt would wait', log)


if __name__ == '__main__':
    unittest.main()
