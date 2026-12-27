#!/usr/bin/env python3
"""Two iPhones (simulators) play online with each other, against Google's emulator of Firebase on this Mac.

What they do stands in UITests/PlaysTogetherTests.swift; .github/workflows/online.yml builds the app and makes the two simulators,
"Anna" and "Berta". The same for Android: Tools/android_together.py.

    npx firebase-tools@15 emulators:exec --only auth,firestore --project demo-amerikano "python3 Tools/ios_together.py build/together"
"""
import glob
import json
import os
import re
import signal
import subprocess
import sys
import time

NAMES = ["Anna", "Berta"]
WATCH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "online_watch.mjs")


def simulator(name):
    found = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
    return next(d["udid"] for devices in found.values() for d in devices if d["name"] == name)


def tell_app(phone, what):
    """An app on a simulator is a program of this Mac. Stopped, it is like an app that iOS has put to sleep in the background."""
    path = f"Devices/{phone}/data/Containers/Bundle/Application/[^/]+/Amerikano.app/Amerikano"
    programs = subprocess.run(["pgrep", "-f", path], capture_output=True, text=True).stdout.split()
    for program in programs:
        os.kill(int(program), what)
    print(f"{signal.Signals(what).name} to {len(programs)} program(s)")


def main(folder):
    folder = os.path.abspath(folder)
    letters = os.path.join(folder, "letters")
    os.makedirs(letters, exist_ok=True)
    phones = {name: simulator(name) for name in NAMES}
    tests = glob.glob("build/DerivedData/Build/Products/*.xctestrun")[0]
    options = ["-parallel-testing-enabled", "NO", "-only-testing:AmerikanoUITests/PlaysTogetherTests"]
    if "-collect-test-diagnostics" in subprocess.run(["xcodebuild", "-help"], capture_output=True, text=True).stdout:
        options += ["-collect-test-diagnostics", "never"]           # a full diagnosis after a failure takes many minutes

    watcher = subprocess.Popen(["node", WATCH, folder])
    logs = {name: os.path.join(folder, name + ".log") for name in NAMES}
    runs, ended = {}, {}
    for name in NAMES:
        runs[name] = subprocess.Popen(
            ["xcodebuild", "test-without-building", "-xctestrun", tests, "-destination", f"id={phones[name]}", *options],
            stdout=open(logs[name], "w"), stderr=subprocess.STDOUT, env={**os.environ, "TEST_RUNNER_PICTURES": folder})

    def read(name):
        return open(logs[name], encoding="utf8", errors="replace").read()

    heard = set()

    def pass_on():
        for name in NAMES:
            for line in re.findall(r"^PLAYED: .*", read(name), re.M):
                if line not in heard:
                    heard.add(line)
                    print(line)

    asleep = False
    while any(run.poll() is None for run in runs.values()):
        time.sleep(1)
        pass_on()
        said = set(os.listdir(letters))
        if not asleep and "Berta puts the phone away" in said and "Berta takes the phone again" not in said:
            time.sleep(5)
            tell_app(phones["Berta"], signal.SIGSTOP)
            asleep = True
        if asleep and ("Berta takes the phone again" in said or "Anna has given up" in said):
            tell_app(phones["Berta"], signal.SIGCONT)
            asleep = False
        for name in NAMES:
            # xcodebuild 26 does not always end after a failed test: one minute after the last line of the test it is stopped.
            if runs[name].poll() is None and re.search(r"^Test Suite '(Selected|All) tests' (passed|failed)", read(name), re.M):
                ended.setdefault(name, time.time())
                if time.time() - ended[name] > 60:
                    print(f"xcodebuild for {name} had to be stopped")
                    runs[name].kill()
    pass_on()
    watcher.terminate()
    agreed = watcher.wait() == 0

    fine = True
    for name in NAMES:
        if f"PLAYED: {name} has met" not in read(name):
            fine = False
            print(f"\n{name} has not played to the end:")
            print("\n".join(re.findall(r"^.*(?:error:|Test Case .*(?:failed|skipped)|\*\* TEST).*$", read(name), re.M)[:12])[:6000] or read(name)[-3000:])
    if not fine:
        raise SystemExit(1)
    if not agreed:
        raise SystemExit("the app and the server do not agree, see above")
    print("Two iPhones meet online, play, leave, fall asleep and come back; nothing was refused.")


if __name__ == "__main__":
    sys.stdout.reconfigure(line_buffering=True)
    main(sys.argv[1] if len(sys.argv) > 1 else "build/together")
