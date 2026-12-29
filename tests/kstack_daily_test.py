"""Use a real Git graph and offline evaluator and board substitutes."""
import json
import os
import runpy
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
        self.catalogue(['implement'], ['animate'])
        self.commit('implement','before')
        self.base = self.git('rev-parse','HEAD')
        self.git('update-ref','refs/remotes/origin/master',self.base)
        self.stub('project-board', f'echo "$*" >> "{self.board}"\nexit "${{FAIL_BOARD:-0}}"')
        self.stub('kstack-check', f'''test ! -e skills || exit 80
echo "$*" >> "{self.calls}"
if [ "$3" = plan ]; then
 git diff --name-only "$2" HEAD -- skills/ | cut -d/ -f1-2 | sort -u | sed "s/^/Required: evaluate /"
elif [ "$3" = evaluate ]; then
 echo 'PRIVATE INPUT'
 if [ "$STOP_ON" = "$4" ]; then kill -KILL "$PPID"; exit 3; fi
 if [ "$TERM_ON" = "$4" ]; then
   echo $$ > "{self.home}/worker"
   kill -TERM "$PPID"
   exec sleep 5
 fi
 if [ "$STALL_ON" = "$4" ]; then exec sleep 8; fi
 test "$FAIL_MODEL" != 1 || exit 2
 echo 'kstack-check: no improvement over current' >&2
 exit 1
else exit 90; fi''')
        driver = self.home/'.local/share/kstack-check/codex-driver.py'
        driver.parent.mkdir(parents=True)
        driver.write_text('# offline')

    def catalogue(self, core, optional):
        def names(group):
            return [dict(name=n) for n in group]

        (self.repo/'kstack.json').write_text(json.dumps(dict(skills=names(core), optional=names(optional))))
        self.git('add', 'kstack.json')

    def test_offline_check_uses_committed_core_and_optional_without_model_or_board(self):
        self.catalogue(['implement', 'missing-core'], ['missing-optional'])
        tip = self.commit('implement','new')
        self.git('update-ref','refs/remotes/origin/master',tip)
        (self.repo/'kstack.json').unlink()
        r = self.job('--check-cases')
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('missing-core', r.stdout)
        self.assertIn('missing-optional', r.stdout)
        self.assertNotIn('implement', r.stdout)
        self.assertFalse(self.calls.exists())
        self.assertFalse(self.board.exists())
        self.git('update-ref','refs/remotes/origin/master',self.base)
        self.assertEqual(self.job('--check-cases').returncode, 0)

    def test_daily_reports_missing_optional_even_without_a_skill_diff(self):
        self.catalogue(['implement'], ['private-new-name'])
        self.git('commit', '-qm', 'pin')
        self.git('update-ref', 'refs/remotes/origin/master', 'HEAD')
        self.assertNotEqual(self.job().returncode, 0)
        self.assertIn('case gaps 1', self.board.read_text())
        self.assertNotIn('private-new-name', self.board.read_text())
        self.assertNotIn(' evaluate ', self.calls.read_text())

    def test_invalid_cases_cannot_reach_a_model(self):
        job = runpy.run_path(str(JOB))
        evaluate = job['evaluate']
        evaluate.__globals__['CASES'] = self.home
        (self.home/'implement.json').write_text('[{"prompt":"incomplete"}]')
        self.assertEqual(evaluate(None, None, 'skills/implement', None, None), 'uncovered')

    def test_new_skill_uses_its_dedicated_cases(self):
        sha = self.commit('ahoy','new')
        self.git('update-ref','refs/kstack/pending/'+sha,sha)
        self.assertEqual(self.job().returncode,0)
        self.assertIn('config/kstack-cases/ahoy.json', self.calls.read_text())
        self.assertIn('held 1',self.board.read_text())

    def test_mistyped_offline_check_never_runs_the_daily_job(self):
        for args in (('--check-case',), ('--check-cases', '--retry-manual')):
            self.assertNotEqual(self.job(*args).returncode, 0)
        self.assertFalse(self.calls.exists())
        self.assertFalse(self.board.exists())

    def test_invalid_catalogue_cannot_pass_offline(self):
        for group in (['../implement'], ['animate'], [None]):
            self.catalogue(group, ['animate'])
            self.git('commit', '-qm', 'invalid catalogue')
            self.git('update-ref', 'refs/remotes/origin/master', 'HEAD')
            self.assertNotEqual(self.job('--check-cases').returncode, 0)
        self.assertFalse(self.calls.exists())
        self.assertFalse(self.board.exists())

    def test_exact_answers_specify_case_and_plain_text(self):
        for path in (JOB.parents[1]/'config/kstack-cases').glob('*.json'):
            for case in json.loads(path.read_text()):
                if case['expected'] in ('yes', 'no'):
                    with self.subTest(skill=path.stem):
                        self.assertIn('lowercase', case['prompt'].lower())
                if case['trigger']:
                    with self.subTest(skill=path.stem):
                        self.assertRegex(case['prompt'].lower(), r'\b(?:without|no) formatting\b')

    def test_code_tokens_are_requested_without_backticks(self):
        sets = JOB.parents[1]/'config/kstack-cases'
        # A correct token wrapped in a Markdown code span fails exact matching.
        for skill, token in (
            ('animation-performance', 'transform'), ('apple-design', 'setPointerCapture'),
            ('axi', '--fields'), ('catch-up', '--force-with-lease'),
            ('delegate-to-model', 'read-only'), ('delegate-to-model', 'workspace-write'),
            ('typescript-best-practices', 'NonEmpty<T>'),
            ('blast-radius', 'tasks.ts'), ('diagnosing-bugs', 'run.py'),
        ):
            with self.subTest(skill=skill, token=token):
                cases = json.loads((sets/(skill+'.json')).read_text())
                case, = [c for c in cases if c['expected'] == token]
                self.assertIn('no formatting or backticks', case['prompt'].lower())

    def test_dedicated_tasks_match_the_driver_contract(self):
        valid = runpy.run_path(str(JOB))['valid_cases']
        sets = JOB.parents[1]/'config/kstack-cases'
        for path in sets.glob('*.json'):
            self.assertTrue(valid(path.stem, path), path.name)
        path = self.home/'demo.json'
        a,b,c = json.loads((sets/'implement.json').read_text())
        for rows in ([a,b], [a,c], [a,a,c], [a,b,dict(c,trigger=0)], [a,b,dict(c,expected=' ')],
                     [a,b,dict(c,prompt='Use $implement')], [a,dict(b,prompt='Use $implement-spec.'),c],
                     [a,b,None], {}, []):
            path.write_text(json.dumps(rows))
            self.assertFalse(valid('implement',path), rows)
        path.write_text('[')
        self.assertFalse(valid('implement',path))
        self.assertFalse(valid('implement',self.home/'missing'))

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

    def job(self,*args,**env):
        return subprocess.run([sys.executable,'-I',JOB,self.repo,*args],env=dict(self.env,**env),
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

    def test_interrupted_first_run_resumes_after_master_moves(self):
        self.commit('domain-modeling','new')
        self.commit('implement','changed')
        tip = self.git('rev-parse','HEAD')
        self.git('update-ref','refs/remotes/origin/master',tip)
        self.git('update-ref','refs/kstack/pending/'+tip,tip)
        self.assertNotEqual(self.job(STOP_ON='skills/implement').returncode,0)
        advanced = self.commit('greploop','later')
        self.git('update-ref','refs/remotes/origin/master',advanced)
        self.assertEqual(self.job().returncode,0)
        self.assertEqual(self.calls.read_text().count('evaluate skills/implement'),2)
        self.assertIn('evaluate skills/greploop',self.calls.read_text())

    def test_a_finished_result_survives_interruption_before_the_report(self):
        self.commit('domain-modeling','new')
        sha = self.commit('implement','after')
        self.git('update-ref','refs/kstack/pending/'+sha,sha)
        self.assertNotEqual(self.job(STOP_ON='skills/implement').returncode,0)
        self.assertEqual(self.job().returncode,0)
        self.assertEqual(self.calls.read_text().count('evaluate skills/domain-modeling'),1)
        self.assertIn('held 2',self.board.read_text())

    def test_a_stalled_evaluation_does_not_starve_the_next_proposal(self):
        first = self.commit('implement','after')
        self.git('update-ref','refs/remotes/origin/master',first)
        second = self.commit('domain-modeling','new')
        self.git('update-ref','refs/kstack/pending/'+second,second)
        result = self.job(STALL_ON='skills/implement',KSTACK_EVAL_TIMEOUT='1')
        self.assertEqual(result.returncode,1,result.stderr)
        self.assertIn('incomplete 1',self.board.read_text())
        self.assertIn('held 1',self.board.read_text())
        self.assertEqual(self.job().returncode,0)
        self.assertEqual(self.calls.read_text().count('evaluate skills/implement'),2)
        self.assertEqual(self.calls.read_text().count('evaluate skills/domain-modeling'),1)

    def test_updater_termination_stops_the_running_check(self):
        sha = self.commit('implement','after')
        self.git('update-ref','refs/remotes/origin/master',sha)
        self.assertNotEqual(self.job(TERM_ON='skills/implement').returncode,0)
        worker = int((self.home/'worker').read_text())
        with self.assertRaises(ProcessLookupError):
            os.kill(worker,0)
        self.assertEqual(self.job().returncode,0)
        self.assertIn('held 1',self.board.read_text())

    def test_pending_work_survives_branch_removal_and_git_cleanup(self):
        sha = self.commit('implement','after')
        ref = 'refs/kstack/pending/'+sha
        self.git('update-ref',ref,sha)
        self.git('switch','-qd',self.base)
        self.git('branch','-f','master',self.base)
        self.assertNotEqual(self.job(FAIL_MODEL='1').returncode,0)
        self.git('update-ref','-d',ref)
        self.git('reflog','expire','--expire=now','--all')
        self.git('gc','--quiet','--prune=now')
        self.assertEqual(self.job().returncode,0)
        self.assertIn('held 1',self.board.read_text())
        self.assertEqual(self.git('for-each-ref','refs/kstack-daily/'),'')

    def test_rewritten_master_uses_its_shared_ancestor_then_advances(self):
        first = self.commit('implement','first')
        self.git('update-ref','refs/remotes/origin/master',first)
        self.assertEqual(self.job().returncode,0)
        self.git('switch','-qd',self.base)
        replacement = self.commit('greploop','rewrite')
        self.git('update-ref','refs/remotes/origin/master',replacement)
        self.assertEqual(self.job().returncode,0)
        later = self.commit('domain-modeling','next')
        self.git('update-ref','refs/remotes/origin/master',later)
        self.assertEqual(self.job().returncode,0)
        self.assertIn('--base '+self.base+' evaluate skills/greploop',self.calls.read_text())
        self.assertIn('--base '+replacement+' evaluate skills/domain-modeling',self.calls.read_text())

    def test_recreated_failures_run_once_and_stop_after_three_attempts(self):
        sha = self.commit('implement','after')
        duplicate = self.git('commit-tree','HEAD^{tree}','-p',self.base,'-m','recreated')
        for commit in (sha,duplicate):
            self.git('update-ref','refs/kstack/pending/'+commit,commit)
        for _ in range(4):
            self.assertNotEqual(self.job(FAIL_MODEL='1').returncode,0)
        self.assertEqual(self.calls.read_text().count('evaluate skills/implement'),3)
        self.assertIn('manual 1',self.board.read_text())
        self.assertEqual(len(self.git('for-each-ref','refs/kstack-daily/').splitlines()),2)
        self.commit('implement','fixed proposal')
        self.git('update-ref','refs/kstack/pending/next','HEAD')
        self.job()
        self.assertIn('held 1',self.board.read_text())

        self.assertEqual(self.job('--retry-manual').returncode,0)
        self.assertEqual(self.calls.read_text().count('evaluate skills/implement'),5)
        self.assertEqual(self.git('for-each-ref','refs/kstack-daily/'),'')

    def test_unrelated_history_does_not_prevent_another_comparison(self):
        unrelated = self.git('commit-tree','HEAD^{tree}','-m','unrelated')
        self.git('update-ref','refs/kstack/pending/'+unrelated,unrelated)
        sha = self.commit('implement','after')
        self.git('update-ref','refs/remotes/origin/kstack-sync/topic',sha)
        self.assertNotEqual(self.job().returncode,0)
        self.assertIn('held 1',self.board.read_text())
        self.assertIn('incomplete 1',self.board.read_text())

if __name__ == '__main__':
    unittest.main()
