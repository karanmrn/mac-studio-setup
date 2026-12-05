#!/usr/bin/env python3
"""Run one self-updater with no input and a time limit.

Usage: noninteractive-upgrade.py [--name NAME] [--timeout SECONDS] [--pty]
                                 [--tail LINES] [--login-hint COMMAND] -- COMMAND [ARGS...]

The updater never gets usable input. Without --pty, stdin is /dev/null.
With --pty, the updater gets a pseudo-terminal that only receives end of file,
for tools that refuse to run without a terminal. When the time limit expires,
the whole process group is stopped and the exit status is 124.
UPDATE_ALL_TIMEOUT sets the default limit (300 seconds).
With --login-hint, an authentication or missing-release error prints one line:
"NAME: needs sign-in: COMMAND".
A failed GitHub release check with status 403 also prints one line.
"""
import argparse
import os
import pty
import re
import select
import signal
import subprocess
import sys
import termios
import time

ANSI = re.compile(rb'\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)|[@-Z\\-_])')
LOGIN_ERRORS = re.compile(
    r'unauthenticated|unauthorized|not (?:logged|signed) in|HTTP 40[134]\b|NoSuchKey',
    re.IGNORECASE)
GITHUB_LIMIT = re.compile(r'(?:403|rate limit).*api\.github\.com|GitHub API returned status 403',
                          re.IGNORECASE)


def default_timeout():
    try:
        return float(os.environ.get('UPDATE_ALL_TIMEOUT', '300'))
    except ValueError:
        return 300.0


def stop_group(proc):
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(proc.pid, sig)
        except ProcessLookupError:
            return
        try:
            proc.wait(timeout=5)
            return
        except subprocess.TimeoutExpired:
            continue


def run_pipe(command, timeout):
    proc = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, start_new_session=True)
    try:
        output, _ = proc.communicate(timeout=timeout)
        return proc.returncode, output, False
    except subprocess.TimeoutExpired:
        stop_group(proc)
        output, _ = proc.communicate()
        return None, output, True


def run_pty(command, timeout):
    master, slave = pty.openpty()
    # Turn off echo so the end-of-file key does not show in the output.
    attrs = termios.tcgetattr(slave)
    attrs[3] &= ~termios.ECHO
    termios.tcsetattr(slave, termios.TCSANOW, attrs)
    proc = subprocess.Popen(command, stdin=slave, stdout=slave, stderr=slave,
                            start_new_session=True)
    os.close(slave)
    # End of file at the start of a line makes any prompt read return nothing.
    os.write(master, b'\x04')
    output = bytearray()
    deadline = time.monotonic() + timeout
    timed_out = False
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            timed_out = True
            stop_group(proc)
            break
        ready, _, _ = select.select([master], [], [], min(remaining, 0.5))
        if ready:
            try:
                chunk = os.read(master, 65536)
            except OSError:
                break
            if not chunk:
                break
            output += chunk
        elif proc.poll() is not None:
            break
    os.close(master)
    returncode = None if timed_out else proc.wait()
    return returncode, bytes(output), timed_out


def clean(output):
    text = ANSI.sub(b'', output).replace(b'\r\n', b'\n').replace(b'\r', b'\n')
    lines = [line.rstrip() for line in text.decode('utf-8', 'replace').split('\n')]
    return [line for line in lines if line.strip()]


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--name')
    parser.add_argument('--timeout', type=float, default=default_timeout())
    parser.add_argument('--pty', action='store_true')
    parser.add_argument('--tail', type=int, default=0)
    parser.add_argument('--login-hint')
    parser.add_argument('command', nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ['--'] else args.command
    if not command:
        parser.error('missing updater command')
    name = args.name or os.path.basename(command[0])

    try:
        runner = run_pty if args.pty else run_pipe
        returncode, output, timed_out = runner(command, args.timeout)
    except OSError as error:
        print(f'{name}: could not start updater: {error.strerror}')
        return 127

    lines = clean(output)
    if timed_out:
        print(f'{name}: timed out after {args.timeout:g} seconds; updater stopped')
        return 124
    if args.login_hint and any(LOGIN_ERRORS.search(line) for line in lines):
        print(f'{name}: needs sign-in: {args.login_hint}')
        return 0
    if returncode != 0 and any(GITHUB_LIMIT.search(line) for line in lines):
        print(f'{name}: GitHub API refused the release check (403, likely a rate limit); '
              'retry later')
        return returncode
    shown = lines[-args.tail:] if args.tail else lines
    for line in shown:
        print(line)
    if returncode != 0:
        print(f'{name}: update failed (exit {returncode})')
    return returncode


if __name__ == '__main__':
    sys.exit(main())
