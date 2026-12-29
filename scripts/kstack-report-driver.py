"""Expose the architecture guide and its HTML template together, as text only."""
import importlib.util
import os
from pathlib import Path
import pwd
import sys

sys.dont_write_bytecode = True
source = Path(pwd.getpwuid(os.getuid()).pw_dir)/'.local/share/kstack-check/codex-driver.py'
spec = importlib.util.spec_from_file_location('trusted_driver', source)
driver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(driver)
observe = driver.observe


class ReportServer(driver.Server):
    template = None
    guide_only = False

    def send(self, **packet):
        contents = (packet.get('result') or {}).get('contentItems')
        if contents is not None:
            template = Path.cwd()/'.agents/skills/improve-codebase-architecture/HTML-REPORT.md'
            if not template.exists() and not template.is_symlink():
                # An older version can have a guide without a companion file.
                self.guide_only = True
                return super().send(**packet)
            driver.check(template.resolve() == template and template.is_file() and template.stat().st_size <= 131072,
                         'The report template is not a regular project input.')
            raw = template.read_bytes()
            self.template = driver.digest(raw)
            # The trusted observer checks the complete list against the server's receipt.
            contents.append(dict(type='inputText', text='HTML-REPORT.md\n'+raw.decode()))
        super().send(**packet)


def report(server, thread, turn, path, trace):
    answer = observe(server, thread, turn, path, trace)
    driver.check(bool(server.template or server.guide_only) == bool(trace['loaded']), 'Incomplete template delivery.')
    trace['template'] = server.template
    return answer


if __name__ == '__main__':
    driver.Server = ReportServer
    driver.observe = report
    driver.main()
