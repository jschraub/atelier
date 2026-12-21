#!/usr/bin/env python3
"""Lazy update worker delegating to a configured external update provider."""
import json
import os
import re
import signal
import subprocess
import sys

from atelier_config import provider_path

BASE_ACTIONS = frozenset(('status', 'check', 'update', 'apply-setup', 'configure-setup'))
SETUP_ACTION = re.compile(r'^setup-[a-z0-9-]+$')


def valid_action(action):
    return isinstance(action, str) and (action in BASE_ACTIONS or bool(SETUP_ACTION.fullmatch(action)))


def stop_bridge(signum, frame):
    # Unwind a blocked provider read through the normal child cleanup path.
    raise SystemExit(0)


def main():
    provider = provider_path('updates')
    if provider is None:
        print(json.dumps(dict(
            type='unavailable',
            message='No update provider configured. Set providers.updates in ~/.config/atelier/config.json to enable desktop updates.',
        )), flush=True)
        return
    try:
        child = subprocess.Popen(
            [str(provider)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
            env=dict(os.environ),
        )
    except OSError:
        print(json.dumps(dict(
            type='unavailable',
            message='Configured update provider could not be started. Verify providers.updates in ~/.config/atelier/config.json.',
        )), flush=True)
        return

    try:
        signal.signal(signal.SIGTERM, stop_bridge)
        for line in sys.stdin:
            request = {}
            try:
                if len(line) > 4096:
                    raise ValueError()
                request = json.loads(line)
                if not isinstance(request, dict) or not valid_action(request.get('action')):
                    raise ValueError()
                if child.poll() is not None:
                    raise RuntimeError('Provider exited')
                child.stdin.write(json.dumps(request) + '\n')
                child.stdin.flush()
                reply = child.stdout.readline()
                if not reply:
                    raise RuntimeError('Provider closed output')
                parsed = json.loads(reply)
                if not isinstance(parsed, dict):
                    raise ValueError()
                print(json.dumps(parsed), flush=True)
            except (OSError, ValueError, TypeError, RuntimeError):
                req_id = request.get('requestId') if isinstance(request, dict) else None
                print(json.dumps(dict(
                    type='result',
                    requestId=req_id,
                    ok=False,
                    message='Update provider action failed. Inspect the configured provider in a terminal. Nothing was retried.',
                )), flush=True)
                if child.poll() is not None:
                    break
    finally:
        if child.poll() is None:
            try:
                child.stdin.close()
            except OSError:
                pass
            try:
                child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                child.terminate()
                try:
                    child.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


if __name__ == '__main__':
    main()
