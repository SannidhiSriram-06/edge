#!/usr/bin/env python3
"""Records what a running Edge service sends while its agent works, as test data.

Each chat runs in a new temporary folder and is removed afterwards. Only the chats made here are removed.
"""
import json, os, random, string, tempfile, time, urllib.request

BASE = "http://127.0.0.1:10200"
MODEL = "hf:LiquidAI/LFM3-1.7B-GGUF/LFM3-1.7B-Q8_0.gguf"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Tests/EdgeKitTests/Fixtures")

def new_id():
    return random.choice(string.ascii_lowercase) + "".join(random.choices(string.ascii_lowercase + string.digits, k=11))

def open_rpc(tag, payload, timeout=30):
    instance = json.load(urllib.request.urlopen(BASE + "/health", timeout=5))["id"]
    body = json.dumps({"_tag": "Request", "id": "1", "tag": tag, "payload": payload, "headers": []}) + "\n"
    return urllib.request.urlopen(urllib.request.Request(BASE + "/rpc", body.encode(), {
        "content-type": "application/ndjson", "x-magnitude-acn-id": instance}), timeout=timeout)

def call(tag, payload):
    for line in open_rpc(tag, payload):
        message = json.loads(line)
        if message["_tag"] == "Exit":
            if message["exit"]["_tag"] != "Success":
                raise RuntimeError(f"{tag}: {message['exit']}")
            return message["exit"].get("value")

def events(session):
    for line in open_rpc("WatchSession", {"sessionId": session}):
        message = json.loads(line)
        if message["_tag"] == "Exit":
            return
        for value in message.get("values", []):
            # A keepalive yields nothing, but lets the caller see the time passing.
            yield value["payload"] if value["_tag"] == "payload" else None

def changes(event):
    """The (path, value) pairs an event sets."""
    if event["type"] == "state":
        view = event["view"]
        yield ["session", "running"], view["session"]["running"]
        yield ["activeTurnId"], view.get("activeTurnId")
        yield ["live", "text"], view["live"]["text"]
    for op in event.get("ops", []):
        yield op["path"], op.get("value")

def record(name, folder, text, mode, stop=False):
    session = new_id()
    call_send = {"sessionId": session, "messageId": new_id(), "text": text, "uploads": [], "savedBlobs": [],
        "mentions": [], "mode": mode, "cwd": folder, "model": MODEL, "reasoningEffort": "none",
        "settings": {"stop": [], "maxOutputTokens": 2048}}
    try:
        call("SendMessage", call_send)
        recorded, turn, ran, stopped, deadline = [], None, False, False, time.time() + 300
        for event in events(session):
            if event:
                recorded.append(event)
            for path, value in changes(event) if event else []:
                if path == ["activeTurnId"] and value:
                    turn = value
                if path == ["session", "running"]:
                    ran = ran or value
                    if ran and not value:
                        deadline = min(deadline, time.time() + 2)
                if stop and not stopped and turn and path[:2] == ["live", "text"] and value:
                    call("StopTurn", {"sessionId": session, "turnId": turn})
                    stopped = True
            if time.time() > deadline:
                break
        home = os.path.expanduser("~")
        with open(os.path.join(OUT, name + ".ndjson"), "w") as out:
            for event in recorded:
                out.write(json.dumps(event, ensure_ascii=False).replace(home, "/Users/me") + "\n")
        print(name, len(recorded), "events")
    finally:
        call("RemoveSession", {"sessionId": session})

def count():
    return len(call("ListSessions", {"offset": 0, "limit": 100})["sessions"])

def main():
    before = count()
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, "sum.ts"), "w") as file:
            file.write("export const sum = (a: number, b: number) => a - b\n")
        record("turn", folder, "Use your tools, one at a time. First read sum.ts. Then edit it so sum adds "
            "instead of subtracting. Then run the shell command: ls", "full")
        record("readonly", folder, "Use your write tool to create a file named note.txt containing hello.", "read_only")
        record("stopped", folder, "Write a story of at least 600 words about a lighthouse.", "full", stop=True)
    print("saved chats before", before, "after", count())

main()
