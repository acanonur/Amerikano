#!/usr/bin/env python3
"""Plays the Android app on a running emulator (or a phone set to English) by pressing the buttons it can see.

The unit tests run unshrunk code. This proves that the file that goes to the store starts, plays, saves the game and
brings it back: sign in as a guest, follow the lesson, start a game, play three turns, close the app, continue the game.

    python3 Tools/android_smoke.py app-release.apk pictures/
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

APP = "com.amerikano.kut"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TABLE = open(os.path.join(ROOT, "android/app/src/main/kotlin/com/amerikano/kut/text/L10nTable.kt"), encoding="utf8").read()
ENGLISH = {key: value.replace("\\$", "$") for key, value in
           re.findall(r'put\("([^"]+)", "(.*)"\)', TABLE[TABLE.index("val en:"):TABLE.index("val enOne:")])}


def text(key):
    """The English text up to the first value that is filled in."""
    return re.split(r"%", ENGLISH[key])[0].strip()


def adb(*args, check=True):
    done = subprocess.run(["adb", *args], capture_output=True)
    if check and done.returncode != 0:
        raise SystemExit(f"adb {' '.join(args)}: {done.stderr.decode(errors='replace')}{done.stdout.decode(errors='replace')}")
    return done.stdout


class Item:
    def __init__(self, node):
        self.words = " ".join(filter(None, [node.get("text"), node.get("content-desc")]))
        self.left, self.top, self.right, self.bottom = map(int, re.findall(r"-?\d+", node.get("bounds")))
        self.clickable = node.get("clickable") == "true"

    def tap(self):
        adb("shell", "input", "tap", str((self.left + self.right) // 2), str((self.top + self.bottom) // 2))


def look():
    """What is on the screen: every word and where it is. The words of a button or a card stand on a node inside the one that
    can be pressed, so a button is found by its words alone and pressed where they are."""
    for _ in range(8):
        out = adb("exec-out", "uiautomator", "dump", "/dev/tty", check=False).decode("utf8", "replace")
        if "<hierarchy" in out:
            xml = out[out.index("<hierarchy"):out.rindex("</hierarchy>") + len("</hierarchy>")]
            return [Item(n) for n in ET.fromstring(xml).iter("node")]
        time.sleep(1)
    raise SystemExit("the screen cannot be read:\n" + out)


def find(words, items=None):
    """What says just these words, or else begins with them, or else has them somewhere inside. A button comes first."""
    items = items or look()
    for fits in (str.__eq__, str.startswith, str.__contains__):
        found = [i for i in items if fits(i.words, words)]
        if found:
            return next((i for i in found if i.clickable), found[0])
    return None


def wait(words, seconds=30, look_for=find):
    end = time.time() + seconds
    while time.time() < end:
        item = look_for(words)
        if item:
            return item
        time.sleep(0.5)
    shot("missing")
    raise SystemExit(f"'{words}' did not appear. On the screen: {[i.words for i in look() if i.words]}")


def press(key, seconds=30):
    wait(text(key), seconds).tap()
    print("pressed", text(key))
    time.sleep(1)


def shot(name):
    with open(os.path.join(FOLDER, name + ".png"), "wb") as f:
        f.write(adb("exec-out", "screencap", "-p"))


def start():
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")


def last_card(items):
    """The last card she holds (never a joker): no other card lies on it."""
    hand = find(text("hand.title"), items)
    hers = [i for i in items if hand and i.top > hand.top and re.search(r"\b(spades|hearts|diamonds|clubs)\b", i.words, re.I)]
    return hers[-1] if hers else None


def number_of_cards(items):
    title = find(text("hand.title"), items)
    return int(re.search(r"\d+", title.words).group()) if title else 0


def play(turns):
    thrown, end = 0, time.time() + 300
    held = 13                                                # she never opens here, so this many cards stay in her hand
    while thrown < turns and time.time() < end:
        items = look()
        no = find(text("claim.pass"), items)
        throw = next((i for i in items if re.fullmatch(text("game.discardCard") + r" \S+", i.words)), None)
        if no:
            no.tap()
        elif throw:
            throw.tap()
            thrown += 1
            print("turn", thrown, "->", throw.words)
        elif number_of_cards(items) > held:                  # she has drawn: a card is picked, then thrown
            card = last_card(items)
            if card:
                card.tap()
        elif find(text("coach.yourTurnDraw"), items) and find(text("game.drawDeck"), items):
            find(text("game.drawDeck"), items).tap()
        time.sleep(0.7)
    if thrown < turns:
        shot("stuck")
        raise SystemExit(f"only {thrown} turns in five minutes. On the screen: {[i.words for i in look() if i.words]}")


def lesson():
    """Goes through the whole lesson, the way somebody does who follows what it says."""
    shot("3-lesson")
    press("common.next")                                     # her cards
    press("common.next")                                     # the goal of the hand
    press("game.drawDeck")
    wait(text("tutorial.step3.done"))
    shot("3-lesson-drawn")
    press("common.next")
    press("hand.autoArrange")
    wait(text("tutorial.step4.done"))
    shot("3-lesson-arranged")
    press("common.next")
    press("coach.openReady")
    wait(text("tray.put"))
    shot("3-lesson-tray")
    press("tray.put")
    wait(text("tutorial.step6.done"))
    shot("3-lesson-opened")
    press("common.next")
    wait("a card in her hand", look_for=lambda _: last_card(look())).tap()
    time.sleep(1)
    shot("3-lesson-throw")
    press("game.discardCard")
    press("tutorial.playReal")
    wait(text("hand.title"))
    time.sleep(3)                                            # the cards are dealt


def main(apk):
    adb("install", "-r", apk)
    adb("logcat", "-c", check=False)
    start()
    wait(text("login.guest"), 60)
    shot("1-first-screen")
    press("login.guest")
    wait(text("home.newGame"))
    shot("2-home")
    press("home.newGame")
    press("newgame.start")
    wait(text("hand.title"))
    lesson()                                                 # the first game begins with the lesson
    shot("3-first-turn")
    play(3)
    shot("4-after-three-turns")
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    time.sleep(1)
    adb("shell", "am", "force-stop", APP)
    start()
    press("home.continue")
    wait(text("hand.title"))
    shot("5-continued")
    log = adb("logcat", "-d").decode("utf8", "replace")
    trouble = [line for line in log.splitlines() if "FATAL EXCEPTION" in line or f"ANR in {APP}" in line]
    if trouble:
        i = log.index(trouble[0])
        raise SystemExit(log[i:i + 4000])
    print("The app starts, plays, saves and comes back.")


if __name__ == "__main__":
    FOLDER = sys.argv[2] if len(sys.argv) > 2 else "build/android-smoke"
    os.makedirs(FOLDER, exist_ok=True)
    sys.stdout.reconfigure(line_buffering=True)              # the log shows when each step was done
    main(sys.argv[1])
