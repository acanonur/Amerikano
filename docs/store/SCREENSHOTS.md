# Screenshots

App Store Connect needs real screenshots of the app (Guideline 2.3.3: they must show the app in use, not only a title or login
screen). They are produced by a GitHub workflow from the real app running in the iOS Simulator, in Turkish and English, so you do
not need a Mac to get them.

## What App Store Connect requires (checked against Apple's page in November 2026)

| Device class | Pixel size (portrait) | Required? |
| --- | --- | --- |
| iPhone 6.9″ (iPhone 17 Pro Max, 16 Pro Max…) | **1320 × 2868** (also accepted: 1290 × 2796, 1260 × 2736) | One of the two iPhone sets below |
| iPhone 6.3″ (iPhone 17 Pro, 16 Pro…) | **1206 × 2622** (also 1179 × 2556) | Apple's page names this class as the required one; a 6.9″ set is scaled down for it, so either is enough. We provide both. |
| iPad 13″ (iPad Pro M5/M4, iPad Air 13″) | **2064 × 2752** (also 2048 × 2732) | **Required**, because the app runs on iPad |

* 1 to 10 screenshots per device class, `.jpg` or `.png`, **no alpha channel / transparency**. The workflow writes JPEG on purpose,
  because the simulator's PNGs carry an alpha channel that App Store Connect rejects.
* If the screens look the same on all sizes you may upload only the largest set per device; Apple scales it down.

## How to get them

1. GitHub → **Actions** → **Screenshots** → **Run workflow** (about 25 minutes: each simulator takes minutes to boot on a shared
   runner; the three devices run side by side). The pictures are saved as the artifact `screenshots`
   (a zip with `tr/` and `en/` folders, each containing `iphone-6.9`, `iphone-6.3` and `ipad-13`).
2. Unzip, open the folder for the language, and drag the files of one device class at a time into the matching box on the version page
   in App Store Connect. Use the `tr` folder for the Turkish localization and `en` for English (U.S.).
3. Rerun the workflow whenever a screen changes.

The workflow uses a Debug-only launch mode (`App/Debug/ScreenshotMode.swift`) that jumps straight to a seeded game, so the pictures are
repeatable and contain made-up player names. That code is compiled out of the Release build and can never ship.

## Files and the order that tells the story best

| File | Screen | Use it? |
| --- | --- | --- |
| `01-table` | The game table in mid-game, her turn to meld or discard: groups on the table, the coach banner, her hand | Yes, first |
| `03-first-turn` | The first turn: "Sıra sizde. Bir kart çekin." | Yes |
| `07-result` | End of a hand with the scores | Yes |
| `02-home` | Home with the "Continue" card | Yes |
| `06-new-game` | Choosing players and level | Yes |
| `05-settings` | Card size, four-colour deck, speed | Yes |
| `08-tutorial` | The guided practice hand | Optional |
| `04-rules` | The rules page | Optional |
| `09-login` | Sign-in screen | **No**: Apple does not want login screens as store screenshots |
| `10-delete-account`, `11-delete-account-verify` | The two steps of "Delete account" (shown with a pretend Apple account) | **No**: only for checking the screens yourself |

The numbering is only the capture order; upload them in the order you like.

The workflow also pushes the same pictures to the branch `ci-store-screenshots` (overwritten on every run), so you can browse them on
GitHub without downloading a zip. Nothing from that branch ever ships with the app.

(`12-mid-draw` and `13-play` exist too, but only when the **Layout check** workflow asks for them: they are for checking that the
table fits on different phone sizes, not for the store. The same goes for `14-lobby-quick`, `18-lobby-quick-host`, `15-lobby-friends`, `16-lobby-host` and
`17-online-menu`: the online lobbies and menu with made-up people, for checking their layout without a Firebase project.)
