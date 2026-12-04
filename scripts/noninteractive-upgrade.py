#!/usr/bin/env python3
"""Run a self-updater without input, with a limit for stalled prompts."""
import subprocess
import sys

try:
    result = subprocess.run(sys.argv[1:], stdin=subprocess.DEVNULL, timeout=300, check=False)
except subprocess.TimeoutExpired:
    print("Updater timed out after 300 seconds", file=sys.stderr)
    sys.exit(124)
sys.exit(result.returncode)
