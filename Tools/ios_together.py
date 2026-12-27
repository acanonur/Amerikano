#!/usr/bin/env python3
"""A real iPhone app (on a simulator) plays online with an Android phone, against Google's emulator of Firebase on this Mac.

The other phone has no screen, because a Mac on GitHub can carry neither an Android emulator nor a second iPhone: it is a Java
program with the lobby, the referee and the guest of the Android app (android/app/src/test/kotlin/com/amerikano/kut/OtherPhone.kt).
What the iPhone does stands in UITests/PlaysTogetherTests.swift; .github/workflows/online.yml builds both. Two complete Android apps:
Tools/android_together.py.

    (cd android && ./gradlew :app:otherPhone)
    SIMULATOR=<id> npx firebase-tools@15 emulators:exec --only auth,firestore --project demo-amerikano \\
        "python3 Tools/ios_together.py android/app/build/other-phone/other-phone.jar build/together"
"""
import glob
import os
import re
import subprocess
import sys
import time

IPHONE, OTHER = "Anna", "Berta"
WATCH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "online_watch.mjs")


def main(jar, folder):
    folder = os.path.abspath(folder)
    letters = os.path.join(folder, "letters")
    os.makedirs(letters, exist_ok=True)
    tests = glob.glob("build/DerivedData/Build/Products/*.xctestrun")[0]
    options = ["-parallel-testing-enabled", "NO", "-only-testing:AmerikanoUITests/PlaysTogetherTests"]
    if "-collect-test-diagnostics" in subprocess.run(["xcodebuild", "-help"], capture_output=True, text=True).stdout:
        options += ["-collect-test-diagnostics", "never"]           # a full diagnosis after a failure takes many minutes

    logs = {name: os.path.join(folder, name + ".log") for name in (IPHONE, OTHER)}

    def start(name, command, **more):
        return subprocess.Popen(command, stdout=open(logs[name], "w"), stderr=subprocess.STDOUT, env={**os.environ, **more})

    def read(name):
        return open(logs[name], encoding="utf8", errors="replace").read()

    def has_met(name):
        return f"PLAYED: {name} has met" in read(name)

    watcher = subprocess.Popen(["node", WATCH, folder])
    runs = {
        OTHER: start(OTHER, ["java", "-Xmx256m", "-Dstdout.encoding=UTF-8", "-jar", jar, OTHER, folder]),
        IPHONE: start(IPHONE, ["xcodebuild", "test-without-building", "-xctestrun", tests, "-destination", f"id={os.environ['SIMULATOR']}", *options],
                      TEST_RUNNER_PICTURES=folder, TEST_RUNNER_TOGETHER="1"),
    }

    heard = set()
    over = None
    while any(run.poll() is None for run in runs.values()):
        time.sleep(1)
        for name in runs:
            for line in re.findall(r"^PLAYED: .*", read(name), re.M):
                if line not in heard:
                    heard.add(line)
                    print(line)
            # Whoever ends too early cannot always say so, and the other one must not wait for nothing.
            if runs[name].poll() is not None and not has_met(name):
                open(os.path.join(letters, f"{name} has given up"), "a").close()
        # xcodebuild 26 does not always end after a failed test: one minute after the last line of the test it is stopped.
        if runs[IPHONE].poll() is None and re.search(r"^Test Suite '(Selected|All) tests' (passed|failed)", read(IPHONE), re.M):
            over = over or time.time()
            if time.time() - over > 60:
                print("xcodebuild had to be stopped")
                runs[IPHONE].kill()
    watcher.terminate()
    agreed = watcher.wait() == 0

    for name in runs:
        if not has_met(name):
            print(f"\n{name} has not played to the end:")
            print("\n".join(re.findall(r"^.*(?:error:|Exception|\*\* TEST|Test Case .*(?:failed|skipped)).*$", read(name), re.M)[:12])[:6000] or read(name)[-3000:])
    if not all(has_met(name) for name in runs):
        raise SystemExit(1)
    if not agreed:
        raise SystemExit("the phones and the server do not agree, see above")
    print("An iPhone and an Android phone meet online, play, leave, close the app and come back; nothing was refused.")


if __name__ == "__main__":
    sys.stdout.reconfigure(line_buffering=True)
    main(*sys.argv[1:3])
