# Store pictures

Both stores want real pictures of the app in use. GitHub makes them from the app itself, in Turkish and English, so you need neither a
Mac nor an Android phone. They show prepared games with made-up names (Hatice, Ayşe, Mehmet, Zeynep, Ahmet) and nothing of real people.

| Store | Workflow (GitHub → **Actions** → name → **Run workflow**) | Where the pictures are |
| --- | --- | --- |
| App Store | **Screenshots** (about 25 minutes) | artifact `screenshots`, and the branch `ci-store-screenshots` to look at them without a zip |
| Google Play | **Android** (about 25 minutes; also runs for every pull request) | artifact `play-store-pictures`; the icon is in `docs/store/play/` |

Run the workflow again whenever a screen has changed. An artifact is at the bottom of the page of its run and is kept for 90 days.

## App Store

### Sizes (checked against [Apple's page](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) on 27 December 2026)

| Device class | Pixels (upright) | Needed? |
| --- | --- | --- |
| iPhone with Dynamic Island, **medium** display (6.3″: iPhone 18 Pro, 17, 16…), folder `iphone-6.3` | **1206 × 2622** (also 1179 × 2556) | **Yes** |
| iPhone with Dynamic Island, **large** display (6.9″: iPhone 18 Pro Max, 17 Pro Max…), folder `iphone-6.9` | **1320 × 2868** (also 1290 × 2796, 1260 × 2736) | No, but it looks sharper on large iPhones. We make both. |
| **iPad 13″**, folder `ipad-13` | **2064 × 2752** (also 2048 × 2732) | **Yes**, because the app runs on iPad |
| iPhone Duo (folds) | 1398 × 2034 closed, 2007 × 2853 opened | Not yet. From April 2027 for every app built with Xcode 27.1 or newer |

1 to 10 pictures for each class, `.jpg` or `.png` without transparency. They are JPEG on purpose: the simulator's PNG files have an
alpha channel, which App Store Connect rejects.

**iPhone Duo:** on 27 December 2026 the game was looked at on its simulator (iOS 27.2), closed and opened. Nothing is cut off; the opened
phone lies on its side and shows the game in the middle. `Tools/screenshots.sh` does not photograph it yet. By hand: with `--display=1`
`xcrun simctl io booted screenshot` takes the closed phone, with `--display=3` the opened one. The buttons at the bottom of its window
(Device Hub, part of Xcode 27) fold and unfold it.

### Uploading

Open the folder of the language (`tr` for Turkish, `en` for English (U.S.)), then the one of the device, and drag `01` to `10` into the
box of that device on the version page in App Store Connect. They are already in the order that tells the story best:

| File | What it shows |
| --- | --- |
| `01-table` | The table in the middle of a game: groups, the yellow box that says what to do, her hand |
| `02-question` | “Mehmet 4♥ attı. İster misiniz?” |
| `03-opening` | The opening tray, ready for the table |
| `04-home` | Home with “Devam Et” and “Online Oyna” |
| `05-result` | A hand she has won: everybody's points, and what the next hand needs |
| `06-new-game` | How many players, how strong, how many hands |
| `07-random-table` | A random table before the game starts |
| `08-tutorial` | The lesson |
| `09-settings` | Card size, four-colour deck, speed |
| `10-rules` | The rules with real cards |
| `11-login`, `12-delete-account`, `13-delete-account-verify` | **Do not upload.** Apple does not want sign-in screens; these are only for checking. |

Files from `20` on (first turn, tray, lobbies…) come from the workflow **Layout check** and are only for checking the layout on more
phones.

The workflow uses a launch mode of the Debug build (`App/Debug/ScreenshotMode.swift`) that opens a screen by its name. It is not in the
Release build, so it can never reach the App Store.

## Google Play

### Sizes (checked against [Google's page](https://support.google.com/googleplay/android-developer/answer/9866151) in December 2026)

| Picture | Google wants | Ours |
| --- | --- | --- |
| App icon | 512 × 512, PNG with 32 bits, at most 1 MB | `docs/store/play/icon-512.png` |
| Feature graphic (the wide picture) | 1024 × 500, JPEG or PNG without transparency | `<language>/feature-graphic.png` |
| Phone | 2 to 8, no side longer than 2.3 times the other | 8 in `<language>/phone`, 1080 × 2340 |
| Tablet 7″ and 10″ | 16:9 or 9:16, 1080 to 7680 pixels a side for 10″ | 8 in `<language>/tablet`, 1440 × 2560: the same files fit both boxes |

### Uploading

Play Console → *Grow users* → *Store presence* → **Store listings**. Choose the language first (Turkish is the default), then drag the
files into their boxes: `01-table`, `02-first-turn`, `03-opening`, `04-question`, `05-result`, `06-home`, `07-random-table`,
`08-settings`. Google asks for a short description of every picture for people who cannot see it: they are in `PLAY_LISTING.md`.

The pictures are drawn by the app's own screens (`android/app/src/test/kotlin/com/amerikano/kut/PlayStoreTest.kt`); the test fails when a
text is cut off or a picture has the wrong size.
