#!/usr/bin/env python3
"""Run a scripted conversation against the Ascend Retail agent with live actions.

Usage: python3 scripts/preview_conversation.py "utterance 1" "utterance 2" ...
"""
import json
import subprocess
import sys

BUNDLE = "Ascend_Retail_Returns_Assistant"


def sf(*args):
    out = subprocess.run(["sf", *args, "--json"], capture_output=True, text=True).stdout
    return json.loads(out[out.index("{"):])


def agent_text(result):
    msgs = result.get("result", {}).get("messages") or []
    texts = [m.get("message") for m in msgs if m.get("message")]
    return "\n".join(texts) if texts else json.dumps(result.get("result") or result)[:1500]


start = sf("agent", "preview", "start", "--authoring-bundle", BUNDLE, "--use-live-actions")
session_id = start.get("result", {}).get("sessionId")
if not session_id:
    print(json.dumps(start, indent=2))
    sys.exit(1)
print("AGENT:", agent_text(start))
for utterance in sys.argv[1:]:
    print("\nSHOPPER:", utterance)
    print("AGENT:", agent_text(sf("agent", "preview", "send", "--authoring-bundle", BUNDLE,
                                   "--session-id", session_id, "-u", utterance)))
sf("agent", "preview", "end", "--authoring-bundle", BUNDLE, "--session-id", session_id)
