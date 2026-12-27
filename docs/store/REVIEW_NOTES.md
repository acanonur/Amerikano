# App Review information

Paste the text below into App Store Connect → your app → the version page → **App Review Information → Notes**.
Fill in your contact details in the fields above it (first name, last name, phone, email): Apple uses them if the
reviewer has a question. **Sign-in required: leave it unchecked**, because the app can be used as a guest.

## Notes (paste this)

```text
Bir El Daha is a Turkish rummy-style card game (Amerikano / Küt) for 3 to 5 players, for iPhone and iPad.

TEST WITHOUT AN ACCOUNT (no login needed)
1. Launch the app and tap "Play as guest" (you may type a name first).
2. Tap "New Game", then "Start Game". The first time, a short lesson of seven steps explains the controls (it can be skipped). Then you play against computer players.

ONLINE PLAY (optional, needs an account)
- "Play Online" needs Sign in with Apple or Google. Any Apple ID works.
- Random table (people who do not know each other): Play Online > Find a Random Table. The table waits about 20 seconds for other players; if nobody joins, computer players sit in the empty seats and the game starts by itself (or tap "Start Now"). One device is enough to see a full game.
- Table for friends: Play Online > Create a Table for Friends > choose how many computer players sit with you > Start Game. Friends join with the table code.
- The game never waits for an absent player: a player who leaves, or does not move for a while, is replaced by a computer.

PLAYERS WHO DO NOT KNOW EACH OTHER (Guideline 1.2)
There is no chat, and players cannot send texts, pictures or links. The only thing they see of each other is the display name (at most 24 characters; by default the first name only, never the family name).
- Terms: the Terms of Use, which forbid offensive names and behaviour, are accepted before signing in (sentence and link next to the sign-in buttons).
- Filter: names with offensive words are hidden automatically and shown as "Player 2".
- Report and block: "Report" next to every other player before the game, or Help > Report and block a player during it. One confirmation sends the report to us and blocks the player at once: the name is hidden and random tables with that player are avoided. Settings > Blocked players takes it back.
- We review reports within 24 hours and disable the accounts of players who break the rules.
- Contact details are on the support page (Settings > Support and contact).

ACCOUNT DELETION (Guideline 5.1.1(v))
Settings > Account > Delete account (also Home > "..." menu next to your name). The app asks for confirmation, then asks you to confirm your identity again with Apple or Google, then deletes the account and the online data.

OTHER INFORMATION
- No in-app purchases, no ads, no tracking, no betting or real-money gambling. Scores are abstract points only.
- The app language follows the device language (English or Turkish) and can be changed in Settings > Language.
- The Terms of Use and the Privacy Policy are linked on the sign-in screen and in Settings; Support and contact is linked in Settings.
- The app stores nothing about the player outside the device unless the player signs in to play online.
```

## Things the reviewer may try, and what happens

| Reviewer does | Result |
| --- | --- |
| Taps **Play as guest** | Home screen with *New Game*, *How to Play*, *Settings*. |
| Taps **Continue with Apple** | Apple sheet; the account is created in Firebase; Home also offers *Play Online*. |
| Taps **Play Online** as a guest | Explains that signing in is needed and shows the Apple and Google buttons right there; after signing in the tables appear in the same place. |
| Taps **Find a Random Table** | A lobby with a countdown; at zero (or on *Start Now*) computers fill the empty seats and the game begins. |
| Taps **Report** next to a player | Asks once, thanks, and hides the name from then on. (With one device only computers sit at the table; they cannot be reported.) |
| Deletes the account | Confirmation → Apple/Google re-confirmation → back to the sign-in screen. |

## If the reviewer asks about user-generated content (Guideline 1.2)

Apple’s rule asks for four things; the notes above answer each of them. Where they are in the code:

| Rule | In the app |
| --- | --- |
| Filter | `NameRules.isPolite` in the core package finds names with offensive words (also written with digits or accents) and `Blocked.hides` hides them; names are cut at 24 characters |
| Report, with a timely answer | `RoomService.report` writes to Firestore → `reports`. **You** have to look at them: the notes promise 24 hours (`docs/RELEASE.md` §12) |
| Block | `Blocked`: the name is hidden and random tables with that player are avoided |
| Contact | the support page, linked in Settings and in the store |

Abusive accounts are disabled in the Firebase console. If the reviewer wants to see the report button with a real second player, offer a
video of two phones, or play against them at an agreed time.
