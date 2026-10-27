#!/usr/bin/env python3
"""The conversation and the programs sent survive a proxy restart. No sockets."""

import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'proxy'))

import agentic_claude  # noqa: E402
import deploy  # noqa: E402


def fresh_agent():
    a = agentic_claude.AgenticClaude.__new__(agentic_claude.AgenticClaude)
    a.conversation, a.deploy_history, a.custom_prompt, a.effort = [], [], None, "medium"
    return a


def test_a_saved_session_comes_back(tmp_path):
    path = str(tmp_path / "s" / "agent_session.pkl")
    a = fresh_agent()
    a.conversation = [{"role": "user", "content": "make simcity"}, {"role": "assistant", "content": "ok"}]
    a.deploy_history = [deploy.build_basic('10 PRINT "HI"', "HI", True)]
    a.custom_prompt, a.effort = "talk like a pirate", "high"
    a.save_session(path)
    b = fresh_agent()
    assert b.load_session(path)
    assert b.conversation == a.conversation and b.custom_prompt == "talk like a pirate" and b.effort == "high"
    assert b.deploy_history[0].name == "HI"


def test_no_file_or_a_damaged_one_means_starting_fresh(tmp_path):
    a = fresh_agent()
    assert a.load_session(str(tmp_path / "none.pkl")) is False
    bad = tmp_path / "bad.pkl"
    bad.write_bytes(b"not a pickle")
    assert a.load_session(str(bad)) is False and a.conversation == []


def test_a_failed_save_never_raises(tmp_path):
    a = fresh_agent()
    a.conversation = [{"role": "user", "content": lambda: None}]     # can't be pickled
    a.save_session(str(tmp_path / "x.pkl"))                          # just logs


def test_test_proxies_keep_their_own_session_file(tmp_path):
    code = "import unified_proxy as u; print(u.SESSION_FILE)"
    proxy_dir = os.path.join(os.path.dirname(__file__), '..', 'proxy')
    env = dict(os.environ, APPLE2_PROXY_CONTROL_DIR=str(tmp_path))
    env.pop("APPLE2_SESSION_FILE", None)
    out = subprocess.run([sys.executable, "-c", code], cwd=proxy_dir, env=env,
                         capture_output=True, text=True).stdout.strip().splitlines()[-1]
    assert out == f"{tmp_path}/agent_session.pkl"
