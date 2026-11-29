# App Review information

Paste the text below into App Store Connect → your app → the version page → **App Review Information → Notes**.
Fill in your contact details in the fields above it (first name, last name, phone, email): Apple uses them if the
reviewer has a question. **Sign-in required: leave it unchecked**, because the app can be used as a guest.

## Notes (paste this)

```text
Bir El Daha is a Turkish rummy-style card game (Amerikano / Küt) for 3 to 5 players, for iPhone and iPad.

TEST WITHOUT AN ACCOUNT (no login needed)
1. Launch the app and tap "Play as guest" (you may type a name first).
2. Tap "New Game", then "Start Game". You play against computer players. The first time, a short practice hand explains the controls.

ONLINE PLAY (optional, needs an account)
- "Play Online" needs Sign in with Apple or Google. Any Apple ID works.
- Random table (people who do not know each other): Play Online > Find a Random Table. The table waits about 20 seconds for other players; if nobody joins, computer players sit in the empty seats and the game starts by itself (or tap "Start Now"). One device is enough to see a full game.
- Table for friends: Play Online > Create a Table for Friends > choose how many computer players sit with you > Start Game. Friends join with the table code.
- The game never waits for an absent player: a player who leaves, or does not move for a while, is replaced by a computer.
- Other players can be reported with the "..." button next to their name in the lobby, or during a game with Help > Report a player (Guideline 1.2). There is no chat; the only thing players see of each other is the display name. Reports go to the developer.

ACCOUNT DELETION (Guideline 5.1.1(v))
Settings > Account > Delete account (also Home > "..." menu next to your name). The app asks for confirmation, then asks you to confirm your identity again with Apple or Google, then deletes the account and the online data.

OTHER INFORMATION
- No in-app purchases, no ads, no tracking, no betting or real-money gambling. Scores are abstract points only.
- The app language follows the device language (English or Turkish) and can be changed in Settings > Language.
- The Privacy Policy is linked on the sign-in screen and in Settings; Support and contact is linked in Settings.
- The app stores nothing about the player outside the device unless the player signs in to play online.
```

## Things the reviewer may try, and what happens

| Reviewer does | Result |
| --- | --- |
| Taps **Play as guest** | Home screen with *New Game*, *How to Play*, *Settings*. |
| Taps **Continue with Apple** | Apple sheet; the account is created in Firebase; Home also offers *Play Online*. |
| Taps **Play Online** as a guest | Explains that signing in is needed and offers to sign out. |
| Taps **Find a Random Table** | A lobby with a countdown; at zero (or on *Start Now*) computers fill the empty seats and the game begins. |
| Deletes the account | Confirmation → Apple/Google re-confirmation → back to the sign-in screen. |

## If the reviewer asks about user-generated content (Guideline 1.2)

The only content one player can show another is the display name (taken from Apple/Google or typed by the player), also at
random tables where players do not know each other. There is no chat, no free text, no photos. The app provides: a **Report this player** option in the lobby and **Help → Report a player** during a game (stored for the
developer, see `RoomService.report`), names limited to 24 characters, and contact details on the support page. Abusive
accounts can be disabled by the developer in the Firebase console. See `docs/RELEASE.md`, “Moderation”.
