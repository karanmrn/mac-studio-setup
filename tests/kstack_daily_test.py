"""Use a real Git graph and offline evaluator and board substitutes."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

JOB = Path(__file__).resolve().parents[1]/'scripts/kstack-daily.py'


class Daily(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()
        self.repo = self.home/'checkout'
        self.repo.mkdir()
        self.bin = self.home/'.local/bin'
        self.bin.mkdir(parents=True)
        self.board = self.home/'board'
        self.calls = self.home/'calls'
        self.env = dict(os.environ, HOME=str(self.home), GIT_CONFIG_NOSYSTEM='1',
                        GIT_AUTHOR_NAME='test', GIT_AUTHOR_EMAIL='test@example.org',
                        GIT_COMMITTER_NAME='test', GIT_COMMITTER_EMAIL='test@example.org')
        self.git('init','-q','-b','master')
        self.commit('implement','before')
        self.base = self.git('rev-parse','HEAD')
        self.git('update-ref','refs/remotes/origin/master',self.base)
        self.stub('project-board', f'echo "$*" >> "{self.board}"\nexit "${{FAIL_BOARD:-0}}"')
        self.stub('kstack-check', f'''test ! -e skills || exit 80
echo "$*" >> "{self.calls}"
if [ "$3" = plan ]; then
 git diff --name-only "$2" HEAD | cut -d/ -f1-2 | sort -u | sed "s/^/Required: evaluate /"
elif [ "$3" = evaluate ]; then
 echo 'PRIVATE INPUT'
 test "$FAIL_MODEL" != 1 || exit 2
 echo 'kstack-check: no improvement over current' >&2
 exit 1
else exit 90; fi''')
        driver = self.home/'.local/share/kstack-check/codex-driver.py'
        driver.parent.mkdir(parents=True)
        driver.write_text('# offline')

    def stub(self, name, code):
        f = self.bin/name
        f.write_text('#!/bin/bash\n'+code+'\n')
        f.chmod(0o700)

    def git(self,*args):
        return subprocess.check_output(['git',*args],cwd=self.repo,env=self.env,text=True).strip()

    def commit(self,name,body):
        skill = self.repo/'skills'/name/'SKILL.md'
        skill.parent.mkdir(parents=True,exist_ok=True)
        skill.write_text(body)
        self.git('add','skills')
        self.git('commit','-qm','change')
        return self.git('rev-parse','HEAD')

    def job(self,**env):
        return subprocess.run([sys.executable,'-I',JOB,self.repo],env=dict(self.env,**env),
                              text=True,capture_output=True,timeout=15)

    def test_pending_tie_is_private_and_does_not_touch_checkout(self):
        sha = self.commit('implement','after')
        self.git('update-ref','refs/kstack/pending/'+sha,sha)
        self.git('switch','-qd',self.base)
        r = self.job()
        self.assertEqual(r.returncode,0,r.stderr)
        self.assertIn('evaluate skills/implement',self.calls.read_text())
        self.assertIn('held 1',self.board.read_text())
        self.assertNotIn('PRIVATE',self.board.read_text()+r.stdout+r.stderr)
        self.assertEqual(self.git('rev-parse','HEAD'),self.base)
        self.assertEqual(self.git('status','--porcelain'),'')
        self.job()
        self.assertEqual(self.calls.read_text().count('evaluate skills/'),1)

    def test_merged_head_skipped_and_missing_cases_reported(self):
        self.git('update-ref','refs/remotes/origin/kstack-sync/old',self.base)
        self.assertEqual(self.job().returncode,0)
        self.assertFalse(self.calls.exists())
        sha = self.commit('other-skill','new')
        self.git('update-ref','refs/remotes/origin/kstack-sync/new',sha)
        self.assertEqual(self.job().returncode,0)
        self.assertIn('uncovered 1',self.board.read_text())
        self.assertIn('evaluate skills/other-skill',self.calls.read_text())

    def test_board_failure_and_model_failure_do_not_lose_work(self):
        sha = self.commit('implement','after')
        self.git('update-ref','refs/remotes/origin/master',sha)
        self.assertNotEqual(self.job(FAIL_BOARD='1',FAIL_MODEL='1').returncode,0)
        self.assertEqual(self.job().returncode,0)
        self.assertIn('incomplete 1',self.board.read_text())
        self.assertIn('held 1',self.board.read_text())

if __name__ == '__main__':
    unittest.main()
