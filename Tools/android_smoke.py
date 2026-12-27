#!/usr/bin/env python3
"""Plays the Android app on a running emulator (or a phone set to English) by pressing the buttons it can see.

The unit tests run unshrunk code. This proves that the file that goes to the store starts, plays, saves the game and
brings it back: sign in as a guest, follow the lesson, start a game, play three turns, close the app, continue the game,
look at the help, play the hand to its end by doing what "Hint" says, look at the scores, start the next hand.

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


def pattern(key):
    """The English text as a regular expression: any words can stand where a value is filled in."""
    return re.sub(r"%(\d+\\\$)?[sd]", ".+", re.escape(ENGLISH[key]))


def says(key, items):
    return any(re.search(pattern(key), i.words) for i in items)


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
        self.typing = node.get("class") == "android.widget.EditText"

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


def can_be_pressed(item, items):
    """The words of a tile stand on the tile itself or on a node inside it; in both cases something of the same size takes the tap."""
    return any(i.clickable and abs(i.left - item.left) < 25 and abs(i.right - item.right) < 25 and
               abs(i.top - item.top) < 25 and abs(i.bottom - item.bottom) < 25 for i in items)


def button(key, items):
    """A button with just these words, or else the tile that has them among others ("Draw a card. 53 cards left"), as a sentence of
    their own: "Your last card! Throw it and you go out." can be pressed, but is not the button "Throw 8♣"."""
    exact = [i for i in items if re.fullmatch(pattern(key), i.words)]
    return next(iter(exact + [i for i in items if re.search(r"(^|\. )" + pattern(key), i.words) and can_be_pressed(i, items)]), None)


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


CARD = r"(\S+ of (spades|hearts|diamonds|clubs)|Joker)"


def is_group(item):
    name, _, held = item.words.partition(": ")
    return bool(held) and all(re.fullmatch(CARD, card, re.I) for card in held.split(", "))


def cards(items):
    """All cards she holds, row by row."""
    title = find(text("hand.title"), items)
    hers = [i for i in items if title and i.top > title.top and re.fullmatch(CARD, i.words, re.I)]
    rows = []
    for card in sorted(hers, key=lambda i: i.top):
        if rows and card.top - rows[-1][0].top < (card.bottom - card.top) // 4:
            rows[-1].append(card)
        else:
            rows.append([card])
    return [card for row in rows for card in sorted(row, key=lambda i: i.left)]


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


def stop(why, picture):
    shot(picture)
    raise SystemExit(f"{why}. On the screen: {[i.words for i in look() if i.words]}")


# What the banner says when she has drawn and has to do something with her cards.
HER_MOVE = ["coach.discardPrompt", "coach.missingToOpen", "coach.missingOneToOpen", "coach.openMissingOne", "coach.missingToFinish",
            "coach.cannotOpenYet", "coach.layOffWait", "coach.layOffAvailable", "coach.lastCard", "coach.noHint",
            "online.timeLeft", "online.timeEnds"]             # nobody has touched the phone for a while: any touch gives more time


def nothing_yet():
    return dict(turns=0, openings=0, added=0, questions=0, thrown=None)


def play_to_the_end(seconds):
    """Asks for a hint in every turn and does what it says, until the hand is over."""
    done = nothing_yet()
    end = time.time() + seconds
    while time.time() < end:
        items = look()
        if button("result.next", items) or button("result.finish", items):
            return done
        one_tap(items, done)
        time.sleep(0.4)
    stop(f"the hand is not over after {seconds} seconds: {done}", "6-stuck")


def one_tap(items, done):
    """What she does next, if there is anything to do: one look, one tap."""
    put = button("tray.put", items) or button("tray.finishHand", items)
    take, no = button("claim.take", items), button("claim.pass", items)
    where = button("table.toFront", items) or button("table.toBack", items) or button("table.swapJoker", items)
    throw = button("game.discardCard", items)
    show = button("game.showOpening", items) or button("game.showNewGroup", items)
    deck = button("game.drawDeck", items) or button("game.endHand", items)
    back = button("online.awayBack", items)
    if back:                                                 # nobody has touched this phone for two turns
        back.tap()
    elif put:
        shot(f"6-tray-{done['openings'] + 1}")
        put.tap()
        done["openings"] += 1
        time.sleep(1)
    elif take and no:                                        # she says yes and no in turn
        done["questions"] += 1
        (take if done["questions"] % 2 else no).tap()
    elif where:
        shot("6-where")
        where.tap()
        done["added"] += 1
    elif throw and says("coach.pickTarget", items):
        add_to_group()
        done["added"] += 1
    elif throw:
        if number_of_cards(items) != len(cards(items)):
            stop(f"{number_of_cards(items)} cards, but {len(cards(items))} can be seen", "6-card-missing")
        throw.tap()
        done["turns"] += 1
        done["thrown"] = throw.words
    elif show:
        show.tap()
    elif deck:
        pile = button("game.drawDiscard", items)
        if says("coach.hintDeck", items) or says("coach.deckOver", items):
            deck.tap()
        elif says("coach.hintPile", items) and pile:
            pile.tap()
        else:
            press("hand.hint")
    elif any(says(key, items) for key in HER_MOVE):
        if says("coach.noHint", items):
            last_card(items).tap()
        else:
            press("hand.hint")


def add_to_group():
    """The picked card fits a group on the table: that group has to be in sight."""
    for _ in range(8):
        items = look()
        group = next((i for i in items if is_group(i) and can_be_pressed(i, items)), None)
        if group:
            shot("6-add-to-group")
            return group.tap()
        # A very full table only has room for a few letters; a tap opens the whole cards.
        strip = next((i for i in items if re.search(pattern("coach.pickTarget"), i.words) and can_be_pressed(i, items)), None)
        if strip:
            strip.tap()
            time.sleep(1)
        time.sleep(0.4)
    stop("she is asked to tap a group that cannot be seen", "6-group-out-of-sight")


def only_the_panel_is_read(name, key="common.close"):
    """With a panel or a question in front, TalkBack does not read the table behind it, or she would look for "Close" among all
    her cards. What `look` finds is what TalkBack is given."""
    time.sleep(1)
    items = look()
    if not button(key, items):
        stop(f"'{text(key)}' is not read", name)
    if says("hand.title", items):
        stop("TalkBack would also read the table behind the panel", name)
    shot(name)


def panels():
    press("game.help")
    only_the_panel_is_read("5-help")
    press("game.helpThisHand")
    only_the_panel_is_read("5-what-this-hand-needs")
    press("common.close")
    press("game.exit")
    only_the_panel_is_read("5-leave", "game.exitStay")
    press("game.exitStay")
    wait(text("hand.title"))


def scores_and_next_hand():
    only_the_panel_is_read("7-result", "result.next")
    press("game.scoreboard")
    shot("7-scores")
    first = text("score.hand") + " 1: "
    wait(first).tap()
    time.sleep(1)
    shot("7-scores-of-one-hand")
    press("common.close")                                    # back to all hands
    press("common.close")
    press("result.next")
    wait(ENGLISH["game.handOf"].replace("%1$d", "2").replace("%2$d", "4"))
    time.sleep(3)                                            # the cards are dealt
    shot("8-second-hand")
    suits = [card.words.split()[-1].lower() for card in cards(look())]
    changes = sum(a != b for a, b in zip(suits, suits[1:]))
    if len(suits) < 13 or changes != len(set(suits)) - 1:
        raise SystemExit(f"the cards of the second hand are not sorted: {suits}")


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


def crash():
    """What the phone wrote when the app closed itself or stood still, or None. Other programs do not count: on Android 7 the tool
    that reads the screen falls over when the screen changes at that moment."""
    log = adb("logcat", "-d", check=False).decode("utf8", "replace")
    trouble = re.search(rf"AndroidRuntime: Process: {APP}\b|ANR in {APP}\b|>>> {APP} <<<", log)
    return trouble and log[max(0, trouble.start() - 300):trouble.start() + 4000]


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
    panels()
    began = time.time()
    done = play_to_the_end(900)
    print(f"the hand is over after {done['turns']} more turns of hers in {time.time() - began:.0f} seconds: {done['openings']} openings and "
          f"new groups, {done['added']} cards added to groups, {done['questions']} questions")
    scores_and_next_hand()
    if crash():
        raise SystemExit(crash())
    print("The app starts, plays, saves, comes back and finishes a hand.")


if __name__ == "__main__":
    FOLDER = sys.argv[2] if len(sys.argv) > 2 else "build/android-smoke"
    os.makedirs(FOLDER, exist_ok=True)
    sys.stdout.reconfigure(line_buffering=True)              # the log shows when each step was done
    main(sys.argv[1])
