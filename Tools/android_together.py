#!/usr/bin/env python3
"""Two Android phones (emulators) play online with each other, against Google's emulator of Firebase on this computer.

The unit tests play online games without a network. This proves the rest: a file made like the one for the store, Google's own
libraries, and firestore.rules, which must not refuse anything the app asks for. Anna and Berta meet at a random table and play a
whole hand; one leaves, then the host leaves; they meet again with a code, lose the connection and get it back; both phones close
the app in the background, and they come back to the table; one is blocked.

    cd android && ./gradlew :app:assembleRelease -PdebugSigned -Ptogether && cd ..
    npx firebase-tools@15 emulators:exec --only auth,firestore --project demo-amerikano \\
        "python3 Tools/android_together.py android/app/build/outputs/apk/release/app-release.apk pictures"

Two emulators have to be running, emulator-5554 and emulator-5556, both in English. An iPhone at one table with an Android phone:
Tools/ios_together.py.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

import android_smoke
from android_smoke import APP, ENGLISH, adb, button, find, look, nothing_yet, one_tap, press, says, shot, start, stop, text, wait

ROOMS = "http://127.0.0.1:8080/v1/projects/demo-amerikano/databases/(default)/documents/"
WATCH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "online_watch.mjs")


class Phone:
    def __init__(self, name, serial, folder):
        self.name, self.serial, self.done = name, serial, nothing_yet()
        self.folder = os.path.join(folder, name.lower())
        os.makedirs(self.folder, exist_ok=True)


def at(phone):
    """Everything from here on happens on this phone."""
    os.environ["ANDROID_SERIAL"] = phone.serial
    android_smoke.FOLDER = phone.folder


def tap(phone, *keys):
    at(phone)
    for key in keys:
        print(f"{phone.name}:", end=" ")
        press(key)


def see(what, seconds=30):
    """Waits until `what` finds something on the screen."""
    return wait(getattr(what, "__doc__", None) or "it", seconds, look_for=lambda _: what(look()))


def people(there, seats=4):
    return ENGLISH["online.players"].replace("%1$d", str(there)).replace("%2$d", str(seats))


def install(phone, apk):
    at(phone)
    adb("shell", "settings", "put", "global", "device_name", phone.name)       # the test build signs in as this person
    adb("install", "-r", apk)
    adb("logcat", "-c", check=False)
    start()
    wait(text("home.online"), 120)
    shot("1-home")


# MARK: At the table

RANKS = dict(zip("A 2 3 4 5 6 7 8 9 10 J Q K".split(), "Ace Two Three Four Five Six Seven Eight Nine Ten Jack Queen King".split()))
SUITS = {"♠": "spades", "♥": "hearts", "♦": "diamonds", "♣": "clubs"}


def spoken(thrown):
    """ "Throw 8♣" -> "Eight of clubs" """
    card = re.sub("[\ufe0e\ufe0f]", "", thrown).split()[-1]
    return f"{RANKS[card[:-1]]} of {SUITS[card[-1]]}" if card[-1] in SUITS else "Joker"


def hand_is_over(items):
    return button("result.next", items) or button("result.finish", items) or next((i for i in items if i.words == ENGLISH["result.waitHost"]), None)


def plate(name, items):
    return next((i for i in items if i.words.startswith(name + ", ") and "card" in i.words), None)


def play(phones, enough, seconds=300):
    """They play in turn, doing what "Hint" says, until it is enough. What one throws has to arrive on the other's phone.
    These phones are slow. Whoever is busy gets more time without asking, 90 + 2 × 60 seconds; only after that the computer finishes the turn."""
    end = time.time() + seconds
    threw, drawing = text("move.discard"), {p.name: time.time() for p in phones}
    while time.time() < end:
        for me in phones:
            at(me)
            items = look()
            if enough(me, items):
                return
            turns = me.done["turns"]
            if button("game.drawDeck", items):
                drawing[me.name] = time.time()
            one_tap(items, me.done)
            if me.done["turns"] == turns:
                continue
            card, late = spoken(me.done["thrown"]), time.time() - drawing[me.name] > 190

            def arrived(_):
                seen = look()
                mine = plate(me.name, seen)
                return hand_is_over(seen) or (mine if mine and (mine.words.endswith(f"{threw} {card}") or late and f", {threw} " in mine.words) else None)

            for other in phones:
                if other is not me:
                    at(other)
                    seen = wait(f"{me.name} … {threw} {card}", 30, arrived)
            by_computer = late and f", {threw} " in seen.words and not seen.words.endswith(card)
            print(f"{me.name}'s time was up, the computer has thrown a card: seen on the other phone" if by_computer else
                  f"{me.name} threw the {card.lower()}: seen on the other phone")
    stop(f"this takes longer than {seconds} seconds: {[(p.name, p.done) for p in phones]}", "stuck")


def turns_each(phones, number):
    """Enough = everybody has thrown this many more cards. (When the hand ends before that, the next one begins by itself.)"""
    goal = {p.name: p.done["turns"] + number for p in phones}
    return lambda me, items: all(p.done["turns"] >= goal[p.name] for p in phones)


def at_the_table(phones, seconds=60):
    """All of them have cards and see each other, but nothing else about each other than the first name."""
    for p in phones:
        at(p)
        wait(text("hand.title"), seconds)
        items = look()
        for other in phones:
            if other is not p and not plate(other.name, items):
                stop(f"{other.name} does not sit at {p.name}'s table", "nobody-there")
        if any("Familyname" in i.words or "@" in i.words for i in items):
            stop("strangers see more than the first name", "too-much")
        shot("3-the-table")


def who_won(phone):
    at(phone)
    items = look()
    if says("result.winnerYou", items):
        return phone.name
    if says("result.draw", items):
        return "nobody"
    return next(m.group(1) for i in items if (m := re.fullmatch(ENGLISH["result.winner"].replace("%s", "(.+)"), i.words)))


def leave(phone):
    tap(phone, "game.exit")
    shot("8-leave")
    tap(phone, "game.exit")
    wait(text("home.online"))


def is_told(phone, sentence, phones, seconds=120):
    """The sentence stands in the banner while the others play; until then the game goes on."""
    said = []

    def seen(me, items):
        if me is phone and any(sentence in i.words for i in items):
            said.append(shot("8-told"))
        return said
    play(phones, seen, seconds)
    print(f"{phone.name} is told: {sentence}")


# MARK: What happens

def random_table(opens, joins):
    for p in (opens, joins):
        tap(p, "home.online")
        wait(text("online.quick"))
    tap(opens, "online.quick")
    wait(people(1))
    tap(joins, "online.quick")
    for p in (joins, opens):
        at(p)
        wait(people(2))
        shot("2-random-table")
    print(f"{joins.name} has found the table of {opens.name}")


def strangers(anna, berta):
    """They meet at a random table, which starts by itself, and play a whole hand. Then the guest leaves."""
    both = [anna, berta]
    random_table(anna, berta)
    at_the_table(both)
    play(both, lambda me, items: hand_is_over(items), 1800)
    for p in both:
        at(p)
        see(hand_is_over, 30)
        shot("7-result")
    winners = [who_won(p) for p in both]
    if winners[0] != winners[1]:
        stop(f"the phones do not agree who won: {winners}", "7-result")
    print(f"the hand is over on both phones: {winners[0]} went out")
    tap(anna, "result.next")
    for p in both:
        at(p)
        wait(ENGLISH["game.handOf"].replace("%1$d", "2").replace("%2$d", "4"))
    play(both, turns_each(both, 1))
    at_the_table(both)
    leave(berta)
    is_told(anna, ENGLISH["online.someoneLeft"].replace("%s", "Berta"), [anna])
    play([anna], turns_each([anna], 1))
    at_the_table([anna])
    leave(anna)


def the_host_leaves(berta, anna):
    both = [berta, anna]
    random_table(berta, anna)
    at(berta)
    if button("online.startNow", look()):                    # or else it has just started by itself
        tap(berta, "online.startNow")
    at_the_table(both)
    play(both, turns_each(both, 1))
    at_the_table(both)
    leave(berta)
    at(anna)
    wait(text("online.hostLeftTitle"))
    shot("8-the-host-has-left")
    tap(anna, "common.ok")
    wait(text("home.online"))


def code_of(items):
    """the code of the table"""
    return next((i for i in items if re.fullmatch(ENGLISH["online.code"] + "( [A-Z0-9]){5}", i.words)), None)


def lower(key):
    """Something further down on a long page."""
    for _ in range(6):
        if button(key, look()):
            return press(key)
        adb("shell", "input", "swipe", "500", "1500", "500", "900", "400")
        time.sleep(1)
    stop(f"'{text(key)}' is not on this page", "missing")


def the_phone_closes_the_app(phone, name):
    """In the background, for want of memory. Nobody is told anything, and when it is opened again the way back is on the home screen."""
    at(phone)
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    for _ in range(10):
        time.sleep(2)
        adb("shell", "am", "kill", APP)
        if not adb("shell", "pidof", APP, check=False).strip():
            break
    else:
        stop("the phone does not close the app", "still-open")
    print(f"{phone.name}'s phone has closed the app")
    start()
    wait(text("home.backToTable"), 60)
    shot(name)
    tap(phone, "home.backToTable")


def friends(anna, berta):
    """A table with a code. The host's phone loses the connection for a while; both phones close the app; then Anna blocks Berta."""
    both = [anna, berta]
    tap(anna, "home.online", "online.createRoom")
    lower("online.openTable")
    letters = see(code_of).words
    shot("2-friends-table")
    tap(anna, "common.back")                                # by mistake: nobody could come with this code any more
    wait(text("online.closeTitle"))
    shot("2-close-the-table")
    tap(anna, "online.closeStay")
    the_phone_closes_the_app(anna, "2-while-she-sends-the-code")
    if see(code_of).words != letters:
        stop(f"this is not the table with the code {letters}", "2-another-table")
    code = letters.replace(ENGLISH["online.code"], "").replace(" ", "")
    tap(berta, "home.online", "online.joinRoom")
    see(lambda items: next((i for i in items if i.typing), None)).tap()
    adb("shell", "input", "text", code.lower())
    time.sleep(1)
    shot("2-code")
    [i for i in look() if i.words == ENGLISH["online.joinRoom"]][-1].tap()
    for p in (berta, anna):
        at(p)
        wait(people(2))
        shot("2-friends-table")
    tap(anna, "online.start")
    at_the_table(both)
    play(both, turns_each(both, 1))

    at_the_table(both)
    at(anna)
    adb("shell", "cmd", "connectivity", "airplane-mode", "enable")
    at(berta)
    wait(ENGLISH["online.hostSilent"], 120)
    shot("8-the-host-is-silent")
    print("Berta is told that the host cannot be reached")
    at(anna)
    adb("shell", "cmd", "connectivity", "airplane-mode", "disable")
    at(berta)
    see(lambda items: plate("Anna", items) and not says("online.hostSilent", items), 120)
    print("the host is back")
    play(both, turns_each(both, 1))

    for p, name in ((berta, "8-back-as-a-guest"), (anna, "8-back-as-the-host")):
        the_phone_closes_the_app(p, name)
        at_the_table(both)
        play(both, turns_each(both, 1))

    at_the_table(both)
    tap(anna, "game.help", "game.reportPlayer")             # she is the only other person, so there is nobody to choose from
    shot("8-report")
    tap(anna, "report.confirm", "common.ok")
    see(lambda items: plate("Player 2", items) and not plate("Berta", items))
    shot("8-blocked")
    at(berta)
    wait(text("hand.title"), 60)
    leave(berta)
    is_told(anna, ENGLISH["online.someoneLeft"].replace("%s", "Player 2"), [anna])
    at_the_table([anna])
    leave(anna)
    return code


def never_again(anna, berta):
    """Berta is blocked: when she sits down at Anna's random table, Anna moves on to another one."""
    both = [anna, berta]
    for p in both:
        tap(p, "home.online")
        wait(text("online.quick"))
    for p in both:
        tap(p, "online.quick")
    for p in both:
        at(p)
        wait(text("hand.title"), 90)
        items = look()
        if any(plate(name, items) for name in ("Anna", "Berta", "Player 2", "Player 1")):
            stop("a blocked player sits at the same random table", "9-together-again")
        shot("9-apart")
    print("a blocked player is not met again at a random table")
    for p in both:
        leave(p)


# MARK: What the server saw

def documents(path):
    """Read with the rights of the owner of the database."""
    request = urllib.request.Request(ROOMS + path + "?pageSize=100", headers={"Authorization": "Bearer owner"})
    found = json.load(urllib.request.urlopen(request)).get("documents", [])
    return [{key: next(iter(value.values())) for key, value in d["fields"].items()} for d in found]


def main(apk, folder, serials):
    anna, berta = (Phone(name, serial, folder) for name, serial in zip(("Anna", "Berta"), serials))
    watcher = subprocess.Popen(["node", WATCH, folder])
    try:
        for p in (anna, berta):
            install(p, apk)
        strangers(anna, berta)
        the_host_leaves(berta, anna)
        code = friends(anna, berta)
        never_again(anna, berta)
    finally:
        for p in (anna, berta):
            at(p)
            with open(os.path.join(p.folder, "log.txt"), "wb") as f:
                f.write(adb("logcat", "-d", check=False))
        time.sleep(1)
        watcher.terminate()
        agreed = watcher.wait() == 0
    reports = documents("reports")
    if [(r["reportedName"], r["roomCode"]) for r in reports] != [("Berta", code)]:
        raise SystemExit(f"the report has not arrived as it should: {reports}")
    if not agreed:
        raise SystemExit("the app and the server do not agree, see above")
    for p in (anna, berta):
        at(p)
        if android_smoke.crash():
            raise SystemExit(f"{p.name}'s app has crashed:\n{android_smoke.crash()}")
    print("Two phones meet online, play, leave, lose the connection or the app and come back; nothing was refused.")


if __name__ == "__main__":
    target = sys.argv[2] if len(sys.argv) > 2 else "build/android-together"
    os.makedirs(target, exist_ok=True)
    sys.stdout.reconfigure(line_buffering=True)
    main(sys.argv[1], target, sys.argv[3:5] or ["emulator-5554", "emulator-5556"])
