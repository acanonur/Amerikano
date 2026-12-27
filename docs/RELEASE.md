# Releasing Bir El Daha: App Store and Google Play

This is the one document to follow from "the code is finished" to "the game is in both stores". Everything that could be prepared and
checked without your accounts is done; this file tells you what is left and exactly how to do it.

> **Prices, screens and wording on Apple's and Google's sites change from time to time.** Where a step names a menu, the intent
> matters more than the exact label.

**The order that saves the most time:** open both accounts first (section 2), because Apple may take days and Google asks a new
personal account for a test with 12 people over 14 days. Then Firebase (section 4), build (5, 6), test (7), stores (8, 9).

## 0. Where things stand

| | Status |
| --- | --- |
| iPhone and iPad app | Builds for the simulator and for the App Store without warnings |
| Android app (phones and tablets, Android 7 and newer) | Builds, shrunk and ready for Google Play; played by a script on Android 7 and Android 16 |
| Rules, computer players, online logic | One engine in Swift, one in Kotlin. Both have to replay the same recorded games card by card |
| Online play: random tables, friends' tables, computers in empty seats, a player who leaves is replaced | Played by the real apps against Google's own copy of Firebase for tests, with your database rules: two Android phones, and an iPhone with an Android phone. **The real server needs your Firebase project and two phones (sections 4 and 7)** |
| Reporting and blocking, hidden rude names, terms of use | Done in both apps (both stores ask for it when strangers meet) |
| Deleting the account in the app and on a web page | Done |
| Security rules of the database | Done, tested against the emulator |
| Store texts in Turkish and English, answers for all questionnaires, notes for the reviewers | Done: `docs/store/` |
| Privacy policy, terms, support page | Written: you add your name and email, then publish (section 3) |
| Pictures for the stores | Made from the real apps: `docs/store/SCREENSHOTS.md` |
| **Accounts at Apple and Google, Firebase project, signing keys** | **Only you can do these (sections 2, 4, 6)** |
| **Test on real phones** | **Only you can do this (section 7)** |

Nobody has run the apps on a real phone yet, and nothing was run against your accounts. Not covered by the checks: how the game feels in
the hand, how the sounds sound, VoiceOver and TalkBack by ear, the real Apple and Google sign-in sheets, the live database.

---

## 1. Decide first (10 minutes)

1. **Online play in version 1.0: decided, it ships WITH online play.** That makes the Firebase project (section 4) **required**, and
   the test with two phones (section 7) has to pass before you submit. It costs a little money once many people play (4.8) and means
   you look at reports (section 12).
   * Both final checks and both release workflows refuse a build without the Firebase file, so an offline-only build cannot go out by
     accident while the store pages promise online play.
   * Fallback, if you ever need to ship without Firebase: set `ALLOW_OFFLINE_RELEASE=1` (an environment variable for the checks, a
     repository variable for the workflows) and take the online lines out of the store texts as `docs/store/LISTING.md` and
     `PLAY_LISTING.md` explain. The apps cope: the online buttons are simply not shown.
2. **The id of the app.** Both apps use `com.amerikano.kut`. It can never be changed after the first upload. If Apple says it is taken,
   choose your own for the iPhone (for example `com.yourname.birelDaha`, section 5.2) **before** you register anything. The two apps do
   not need the same id. For Android it is `applicationId` in `android/app/build.gradle.kts`.
3. **The name.** The plan is `Bir El Daha: Amerikano Küt`. On the App Store names are unique; if it is taken, App Store Connect tells you
   when you create the app. Try `Bir El Daha - Amerikano` or similar and update `docs/store/LISTING.md`.
4. **Who is the publisher?** With a personal account both stores show your **legal name**. Google also shows your country and your
   contact email ([Google's list](https://support.google.com/googleplay/android-developer/answer/13628312)). To show a business name you
   need an organization account at both (a free D-U-N-S number, which can take weeks). An organization account at Google also skips the
   12-person test.
5. **Where the web pages live.** The default is GitHub Pages at `https://acanonur.github.io/Amerikano/`. A domain you own is fine too; then
   change the URLs in `App/Services/AppLinks.swift`, `android/.../screens/Parts.kt` (`Links`) and in `docs/store/`.

---

## 2. Accounts (one time)

### 2.1 Apple Developer Program

Enroll at <https://developer.apple.com/programs/enroll/> (about US$99 per year, local price at checkout). You need an Apple ID with
two-factor authentication and identity verification. Approval takes minutes to a few days.

* **App ID with "Sign in with Apple":** developer.apple.com → *Certificates, Identifiers & Profiles* → *Identifiers* → **+** → *App IDs* →
  *App* → Description `Bir El Daha`, **Bundle ID: Explicit**, your bundle ID → under **Capabilities** tick **Sign in with Apple** →
  Register.
* **The app in App Store Connect:** <https://appstoreconnect.apple.com> → **Apps** → **+** → **New App**: Platform *iOS*, name, primary
  language *Turkish*, the bundle ID you registered, SKU (any private text, e.g. `birelDaha-ios-001`), *Full Access*.

### 2.2 Google Play Console

Register at <https://play.google.com/console/signup> (US$25 once). Google checks your identity, your email and your phone number, and may
ask you to confirm with the Play Console app that you have an Android phone.

* **New personal accounts have to test first:** before the game can go public you need a closed test with **at least 12 people who stay
  in it for 14 days without a break** ([Google's rule](https://support.google.com/googleplay/android-developer/answer/14151465)). Start
  collecting Gmail addresses of family and friends with Android phones now; section 9.3 says what they have to do.
* **Create the app:** *Create app* → the answers are in `docs/store/PLAY_ANSWERS.md` §1.

---

## 3. Placeholders and web pages

The pages contain three placeholders. Search for `{{` in `docs/*.html` and `docs/store/*.md`:

| Placeholder | What to put |
| --- | --- |
| `{{DEVELOPER_NAME}}` | The name you enrolled with. It is public. |
| `{{CONTACT_EMAIL}}` | A support address players can write to. It is public: use a dedicated address. People also use it to ask for the deletion of their account, so read it. |
| `{{FIRESTORE_REGION}}` | Where you create the database (section 4.4), e.g. `Europe (eur3)`. |

(A fourth one, `{{TEST_LINK}}` in `docs/store/PLAY_TEST.md`, is for later: the link of your closed test, section 9.3.)

In the folder of the project (this edits the files in place; check the result with `git diff`):

```bash
export NAME='Your Name' EMAIL='you@example.com' REGION='Europe (eur3)'
perl -pi -e 's/\{\{DEVELOPER_NAME\}\}/$ENV{NAME}/g; s/\{\{CONTACT_EMAIL\}\}/$ENV{EMAIL}/g; s/\{\{FIRESTORE_REGION\}\}/$ENV{REGION}/g' docs/*.html docs/store/LISTING.md docs/store/PLAY_LISTING.md
```

The privacy policy and the terms are written from what the apps really do; they are not
legal advice. Read both once, and have somebody you trust read them too, especially the Turkish KVKK parts.

**Publish the pages** (after your changes are on the `main` branch): GitHub → repository **Settings** → **Pages** → *Build and
deployment*: **Deploy from a branch**, Branch **main**, Folder **/docs** → Save. After a minute these must open in a browser:

* <https://acanonur.github.io/Amerikano/privacy.html>
* <https://acanonur.github.io/Amerikano/terms.html>
* <https://acanonur.github.io/Amerikano/support.html>

(Everything else in `docs/` becomes readable too, including the design notes. The repository is public anyway.)

---

## 4. Firebase (one project for both apps)

People with an iPhone and people with an Android phone sit at the same tables, so both apps have to be in the **same** project.

### 4.1 Project

<https://console.firebase.google.com> → **Add project** → name it → **look at the project ID below the name and change it to something
friendly such as `bir-el-daha`** (it cannot be changed later, and players see it, see 4.5) → **turn Google Analytics off** (the privacy
policy promises there is none) → Create.

### 4.2 iPhone app

Project overview → **Add app** → iOS → Apple bundle ID = your bundle ID → Register → **download `GoogleService-Info.plist`** into the
`App/` folder. Skip the SDK steps. Git ignores the file on purpose.

### 4.3 Android app

Project overview → **Add app** → Android → package name `com.amerikano.kut` → Register → **download `google-services.json`** into
`android/app/`. Skip the SDK steps. Git ignores this file too.

### 4.4 Firestore

**Build → Firestore Database → Create database** → choose a **location** (it cannot be changed later; for Turkish players pick a European
one such as `eur3` or `europe-west`) → **Production mode**.

### 4.5 Sign-in

**Build → Authentication → Get started → Sign-in method**:

* **Google** → Enable (public-facing name `Bir El Daha`, and choose a support email). Both apps use it. Until Google has checked your
  branding, its sign-in page shows the project's web address (`bir-el-daha.firebaseapp.com`) and not the name of the game. Signing in works
  all the same, so this can wait. The check is asked for on the *Branding* page of Google Cloud's *Google Auth Platform* and needs a home
  page and a privacy policy on a web address of your own ([Google's rules](https://support.google.com/cloud/answer/15549049)).
* **Apple** → Enable. Then, so that deleting an account can also cut Apple's link to the app: developer.apple.com → *Keys* → **+** → tick
  *Sign in with Apple* → Configure (pick your App ID) → Register → **download the `.p8` once**, note the **Key ID**. Back in Firebase's
  Apple provider open *OAuth code flow configuration* and enter your **Team ID**, the **Key ID** and the text of the `.p8`. The app deletes
  accounts even if this is missing, but then Apple's token cannot be revoked. (The Android app offers Google only.)

### 4.6 Fingerprints, or Google sign-in fails on Android

Google only signs people in when it knows who signed the app. Firebase → *Project settings* → *Your apps* → the Android app → **Add
fingerprint**. You need the SHA-1 of:

1. **Your upload key** (section 6.1), for builds you install yourself. `python3 Tools/preflight_android.py app-release.aab` prints it.
2. **Google's own keys**, with which the store signs the app again. They exist after your first upload: Play Console → *Protected with
   Play* → *Play Store distribution* → *Go to Play app signing* → *App signing key*. **Add every SHA-1 you find there. A new app has
   three**: one for phones up to Android 16 and two for Android 17 and newer
   ([Google's page](https://support.google.com/googleplay/android-developer/answer/9842756), "Register with API providers"). **This is the
   step everybody forgets:** the app works on your desk, and "Continue with Google" fails in the app from the store, or only on the newest
   phones.

After every change here, and after enabling Google in 4.5, **download both files again**: only the new `GoogleService-Info.plist` contains
`CLIENT_ID` and `REVERSED_CLIENT_ID`, and only the new `google-services.json` contains the ids for Android. (You do not need a new upload
for Google's fingerprints: Google checks them on its side.)

### 4.7 Security rules and automatic clean-up

**First switch the project to the Blaze plan and set a budget alert (4.8).** The automatic clean-up only works with billing switched on
([Google's list](https://firebase.google.com/docs/firestore/quotas)).

**In the browser:**

1. Firebase console → *Firestore Database* → **Rules** → replace everything there with the text of `firestore.rules` → **Publish**
   ([Firebase's page](https://firebase.google.com/docs/rules/manage-deploy)).
2. [Google Cloud console → Databases](https://console.cloud.google.com/firestore/databases) → your project → `(default)` →
   **Time-to-live** → **Create Policy**: collection group `rooms`, timestamp field `expireAt`. The same again for `views`, `actions` and
   `reports` ([Firebase's page](https://firebase.google.com/docs/firestore/ttl)).

**Or with the Firebase tools** (needs Node.js), which do both at once:

```bash
npm install -g firebase-tools
firebase login
firebase use --add            # choose your project
firebase deploy --only firestore
```

From then on tables, views, moves and reports are deleted automatically, usually within a day after their `expireAt` has passed. The
privacy policy promises this, so look at the page **Time-to-live** once more: all four must be listed there.

**Publish the rules before you submit, and again whenever `firestore.rules` changes.** The reviewers test online play; with the default
locked rules they would see errors and the app would be rejected. No composite index is needed. If you ever see "The query requires an
index", open the link in that message once.

### 4.8 Cost

Playing against the computer never touches Firebase. Online, every move is written for each *human* player (computers need no copy), so a
game over all 16 hands uses roughly 2,500 writes per person, and a short game of 4 hands about a quarter of that. 20,000 writes a day are
free ([Google's list](https://firebase.google.com/docs/firestore/quotas)): enough for testing, not for many players. So switch the project
to the pay-as-you-go **Blaze** plan (Firebase console → *Upgrade*) and set a **budget alert** (Google Cloud → *Billing* → *Budgets &
alerts*). The daily free amount stays free there too; a long game above it costs about a cent.

---

## 5. Build the iPhone app

You need a Mac with **Xcode 26 or newer** (Apple accepts only uploads built with the iOS 26 SDK) and [Homebrew](https://brew.sh). All
commands go into the app *Terminal*. No Mac: section 5.5.

### 5.1 Get the code and look at the game

```bash
brew install xcodegen
git clone https://github.com/acanonur/Amerikano.git ~/BirElDaha
cd ~/BirElDaha
xcodegen generate && open Amerikano.xcodeproj
```

The very first time Xcode asks which components you want: iOS is enough. Then choose an iPhone simulator at the top of the Xcode window and
press Run (⌘R). That needs no account. The online buttons stay hidden until the Firebase file is there. A newer version later:
`git pull && xcodegen generate`.

### 5.2 Your personal settings

In the folder of the project, with your 10-character Team ID (developer.apple.com → *Membership details*) and the **new**
`GoogleService-Info.plist` (4.6) in your Downloads folder:

```bash
echo "DEVELOPMENT_TEAM = ABCDE12345" > Config/Local.xcconfig
cp "$(ls -t ~/Downloads/GoogleService-Info*.plist | head -1)" App/GoogleService-Info.plist
echo "GOOGLE_CLIENT_ID = $(/usr/libexec/PlistBuddy -c 'Print :CLIENT_ID' App/GoogleService-Info.plist)" >> Config/Local.xcconfig
echo "GOOGLE_REVERSED_CLIENT_ID = $(/usr/libexec/PlistBuddy -c 'Print :REVERSED_CLIENT_ID' App/GoogleService-Info.plist)" >> Config/Local.xcconfig
xcodegen generate
```

* Git ignores both files. If the two Google lines are missing, the app hides the Google button instead of crashing.
* If you do not use the default id, add the line `PRODUCT_BUNDLE_IDENTIFIER = com.yourname.birelDaha` to `Config/Local.xcconfig`.

### 5.3 Run it on your iPhone

Sign in once under *Xcode → Settings → Accounts*. Target **Amerikano** → *Signing & Capabilities*: *Automatically manage signing* on, your team
selected, **Sign in with Apple** listed (Apple gives this only to paid accounts, so a free one runs the simulator only). Plug in an iPhone,
choose it and press Run. Then do the tests in section 7.

### 5.4 Archive and upload

```bash
xcodebuild archive -project Amerikano.xcodeproj -scheme Amerikano -configuration Release -destination 'generic/platform=iOS' -archivePath build/Amerikano.xcarchive -allowProvisioningUpdates CURRENT_PROJECT_VERSION=1
Tools/preflight.sh build/Amerikano.xcarchive/Products/Applications/Amerikano.app --release
open build/Amerikano.xcarchive
```

1. The first command must end with `ARCHIVE SUCCEEDED`, the second with `PREFLIGHT PASSED` (it also catches `{{PLACEHOLDERS}}` you forgot).
2. The third opens the archive in Xcode: **Distribute App** → **App Store Connect** → **Distribute**.
3. The build appears in App Store Connect → **TestFlight** after Apple has processed it (usually 10 to 30 minutes).

The first command does the same as *Product → Archive* in Xcode with the destination **Any iOS Device (arm64)**. Everything but signing and
uploading was tried on GitHub's Macs, with Xcode 26.6 and with Xcode 27.1; these two need your account.

**Every new upload needs a higher build number.** Raise `CURRENT_PROJECT_VERSION` in the command (or in `project.yml`, if you archive in Xcode)
before each upload, and `MARKETING_VERSION` in `project.yml` when the version players see changes (1.0 → 1.1).

### 5.5 Without a Mac

`.github/workflows/release.yml` builds, signs and uploads to TestFlight from GitHub's Macs. It needs secrets (see the top of the file): your
Team ID, an App Store Connect API key (*Users and Access* → *Integrations* → generate a key with the **Admin** role) and
`GoogleService-Info.plist` as base64. Merge to `main` first, then Actions → **Release to TestFlight** → *Run workflow*.

It has **not** been run with real credentials. If it fails, the log names the step; the usual culprits are a wrong Team ID, a key without
the Admin role, or an App ID without Sign in with Apple.

---

## 6. Build the Android app

Works on Windows, macOS and Linux with **Android Studio** (<https://developer.android.com/studio>). Without it: section 6.3.

### 6.1 Your upload key (once)

The upload key proves to Google that an update comes from you. Make it once and **keep the file and its passwords in a safe place, never
in the repository** (git ignores `*.jks`). If it is ever lost, Google can replace it on request. If you already have an `upload.jks` with its
password, go on with `keystore.properties` below.

* In Android Studio: open the folder `android/` → **Build → Generate Signed App Bundle or APK** → *Android App Bundle* → *Create new…*, or
* with Java on the command line:

```bash
keytool -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

Then create `android/keystore.properties` (git ignores it). The path is counted from the folder `android/`:

```text
storeFile=../../upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

### 6.2 Build the file for the store

With `google-services.json` in `android/app/` (4.3):

```bash
cd android && ./gradlew :app:bundleRelease && cd ..
python3 Tools/preflight_android.py android/app/build/outputs/bundle/release/app-release.aab --release
```

It must end with `PREFLIGHT PASSED`, and it prints the fingerprint of your key for section 4.6. The file to upload is
`android/app/build/outputs/bundle/release/app-release.aab`. To try the game on your own phone first, plug it in and press **Run** in Android
Studio.

**Every upload needs a higher number:** `./gradlew :app:bundleRelease -PversionCode=2`, then 3, 4, … and `-PversionName=1.1` when the version
people see changes.

### 6.3 Without Android Studio

`.github/workflows/release-android.yml` builds and signs the same file on GitHub. It needs five secrets (see the top of the file). Merge to
`main` first, then Actions → **App bundle for Google Play** → *Run workflow*, and download the file at the bottom of the run's page. It
counts the numbers by itself (101, 102, …). It has **not** been run with real keys.

---

## 7. Test it yourself before Apple and Google do (required)

iPhone: through TestFlight (App Store Connect → *Users and Access* → add yourself → *TestFlight* → *Internal Testing*) or from Xcode.
Android: through the **internal test** in Play Console (section 9.2) or from Android Studio.

**On each of the two:**

* [ ] Start → **Misafir olarak oyna / Play as guest** → New Game → play a whole short game. Arrange cards, use Hint, Tidy Up and Undo, leave and
      come back with *Continue*.
* [ ] The sounds: are they pleasant and not too loud? (They were computed; nobody has heard them on a phone yet.)
* [ ] The first-time lesson runs; Settings (card size, language, speed) work; the rules open.
* [ ] Settings → **Terms**, **Privacy Policy** and **Support** open in the browser (section 3).
* [ ] Set the phone to its largest letters and look at the table once. On an iPad or Android tablet turn it on its side.
* [ ] Sign in. **Play Online → Find a Random Table**: a countdown of about 20 s runs, then computers sit down and a game starts.
* [ ] **Create a Table for Friends** → choose the number of computers → Start → play a hand.
* [ ] Settings → Account → **Delete account** → you land on the first screen, and in Firebase → Authentication the user is gone.

**With two phones, best one iPhone and one Android (this is the test that matters most):**

* [ ] Random table: A taps *Find a Random Table*, B does the same within 10 s. B lands at A's table, both see two people. Play a hand.
* [ ] Friends' table: A creates it and sends the invitation with WhatsApp; B copies the whole message, presses **Kodla Katıl / Join with a
  Code** and pastes it: only the code stays in the field. Play a hand. Then the other way round, so that each phone was the host once.
* [ ] The same once more, but before B arrives, swipe the app away on A and open it again: **Masaya Dön / Back to the Table** leads to the
  table with the same code. When A starts the game, both get their cards and B can play.
* [ ] B taps **Bildir / Report** next to A. A's name becomes "Oyuncu 2 / Player 2" on B's phone, the report is in Firestore → `reports`, and in
      B's settings A can be unblocked.
* [ ] B leaves the running game from the menu: on A a computer takes the seat and the game goes on.
* [ ] B does nothing in a turn: before the end the phone gives a signal and says how many seconds are left. Any touch gives more time.
* [ ] B does nothing for a few minutes: the seat is played for B, B is told which card was thrown, and B gets the seat back with one tap.
* [ ] Press the side button on A (the host): after about 45 s B is told that the host cannot be reached. Open the game on A again: it goes on,
  and whoever was in turn still has the time that was left.
* [ ] Swipe the app away on B in the middle of a hand and open it again: the first page now says **Masaya Dön / Back to the Table**. One tap and
  B is back at the same table. Then the same on A (the host). It works for 30 minutes.
* [ ] A leaves the game: B is told that the table has closed and goes back to the menu.

If anything fails, fix it before submitting: the reviewers do exactly these things.

---

## 8. App Store Connect

Everything to paste is in `docs/store/`:

1. **App Information**: name, subtitle, categories, content rights, privacy policy URL → `LISTING.md`, `CONNECT_ANSWERS.md` §1.
2. **Pricing and Availability**: Free → `CONNECT_ANSWERS.md` §2.
3. **Age Rating** → `CONNECT_ANSWERS.md` §3 (expected: 4+).
4. **App Privacy** → `CONNECT_ANSWERS.md` §4, then *Publish*.
5. **Export compliance** → §5; **EU trader status** (*Business* → *Compliance* → *Digital Services Act*) → §6.
6. **Version 1.0 page**: texts → `LISTING.md`; **screenshots** → `SCREENSHOTS.md`; the **build** from TestFlight; **App Review
   Information** → `REVIEW_NOTES.md`; *Version Release*: **Manually release**.
7. Add the English (U.S.) localization and fill it from the English half of `LISTING.md`.

Then **Add for Review → Submit to App Review**.

---

## 9. Google Play Console

### 9.1 Fill in the forms

1. *Monitor and improve* → *Policy and programs* → **App content**: every form → `docs/store/PLAY_ANSWERS.md` §2 to §4.
2. *Grow users* → *Store presence* → **Store listings**: texts → `PLAY_LISTING.md`; icon, feature graphic, screenshots → `SCREENSHOTS.md`,
   "Google Play".
3. Countries: all, or Turkey first if you prefer to start small. (Games in **South Korea** can need a local rating.)

### 9.2 Internal test (minutes after the upload)

*Test and release* → *Testing* → **Internal testing** → *Create new release* → upload `app-release.aab` → testers: your own Gmail address →
open the invitation link on your Android phone and install. **Now add Google's three fingerprints to Firebase (4.6, number 2)**, then do
section 7. The store page and the forms do not have to be finished for this test. Put only yourself and one or two helpers here: whoever
joins the internal test cannot take part in the closed one
([Google's rule](https://support.google.com/googleplay/android-developer/answer/9845334)).

### 9.3 Closed test (new personal accounts: 12 people, 14 days)

The message for the testers, what to ask them, and the answers for Google's form are in `docs/store/PLAY_TEST.md`.

1. *Testing* → **Closed testing** → the track *Alpha* → *Create new release* → use the same file → testers: a list of Gmail addresses →
   *Send for review*.
2. When it is approved, send everybody the link. Each person has to **open the link, press "Become a tester" and install the game**. An
   address on the list alone does not count. Invite 15 or more, so that one who leaves does not start the 14 days again.
3. Ask them to play now and then, write down what they say, and upload improvements when needed: Google asks about both.
4. After 14 days: *Dashboard* → **Apply for production** → three groups of questions about the test, the game and what you changed. The answer
   usually takes up to seven days.

### 9.4 Production

*Test and release* → **Production** → countries → *Create new release* → *Add from library* (the tested file) → release notes from
`PLAY_LISTING.md` → *Next* → *Save and publish*. Under *Publishing overview* turn **Managed publishing** on if you want to press the last
button yourself, for example to open both stores on the same day.

---

## 10. After you submit

* Apple usually answers in 1 to 2 days, Google can take up to a week for the first version. Status changes arrive by email.
* **Rejected?** Read the message, fix or answer, and submit again. Section 11 has the usual causes.
* **Approved?** App Store: **Release This Version**. Google Play: *Publishing overview* → *Publish changes*. The store pages can take a few hours
  to appear.
* Both store pages are there? Then put their two links behind the code in the invitation, so that a friend who does not have the game yet
  can get it with one tap: `online.shareText` in `App/Localization/L10n.swift`, then `python3 Tools/make_android_strings.py`. It goes out with
  the next update. The code is still found when the whole message is pasted.
* Updates: change the code, raise the numbers (5.4, 6.2), build, upload, write what is new, submit again. A change of the rules has to go into
  **both** apps: they share tables. Release such an update in both stores at about the same time.

---

## 11. If it is rejected

| Rule | Typical message | What the apps already do / what to answer |
| --- | --- | --- |
| Apple 2.1 | "could not sign in", "features did not work" | Are the database rules published (4.7)? Did section 7 pass on a real phone? Guest play needs no server. |
| Apple 4.8 | Google offered without an equivalent | Sign in with Apple is offered next to Google. |
| Apple 5.1.1(v), Google "Account deletion" | no way to delete the account | Settings → Account → Delete account, and the page `support.html#delete` for people without the app. |
| Apple 5.1.1(i), Google "User Data" | privacy policy missing | The page is published (3), its address is in the store form and in the app. |
| Apple 1.2, Google "User-generated content" | filtering, reporting, blocking, contact | *"There is no chat and no free-form content. Players see each other's display names (at most 24 characters). Terms are accepted before signing in. Names with offensive words are hidden automatically. Every other player has a Report button before and during a game; it sends a report to us and blocks the person on that phone at once: their name is hidden and random tables with them are avoided. We review reports within 24 hours and disable abusive accounts. Contact details are on the support page."* |
| Apple 2.3, Google "Metadata" | pictures do not match | They come from the real apps. Make them again when the screens change. |
| Apple 4.0 (iPad) | layout problems on iPad | Run the Layout check workflow, look at the iPad pictures, fix, upload a new build. |
| Apple 5.3, Google "Gambling" | a card game | No money, chips or betting anywhere; both questionnaires say so. |
| Google "Data safety" | the form does not match the app | The answers in `PLAY_ANSWERS.md` §4 describe this code. Did you add a library? |
| Google, production access | "testers were not engaged" | Test longer with people who really play, and describe what you changed because of them. |

---

## 12. Moderation and operations (online play)

* **Reports**: Firebase console → Firestore → collection `reports`: who was reported, under which name, at which table, by whom, when. Look at
  them **every day at the beginning**: both stores expect that reports are dealt with quickly, and the notes for Apple's reviewer promise 24
  hours. They delete themselves after about six months.
* **Lock out an abusive player**: Firebase → Authentication → Users → find the `reportedUid` → ⋮ → **Disable account**. They cannot sign in
  again; a session that is already open ends within about an hour.
* **Somebody asks you to delete their data** by email: Authentication → Users → delete the user, and Firestore → delete tables where `hostUid`
  is that id. Reply within a month at the latest.
* **The phone of whoever opened the table is the referee.** It runs the rules and plays the computers; its screen stays awake while a table is
  open. If that phone is locked the game pauses for everybody and the others are told after about 45 s; when that person leaves, the game ends
  for all. Everyone else who leaves is replaced by a computer. If random tables become popular, the upgrade is a referee on a server (Cloud
  Functions). That is a separate project.
* **Crashes**: App Store Connect → *TestFlight/Analytics → Crashes*; Play Console → *Monitor and improve* → *Android vitals*. The apps send
  nothing by themselves.

---

## 13. What the automatic checks cover

| Workflow | When | What |
| --- | --- | --- |
| `ci.yml` | every push | texts in both languages, lengths of the store texts, engine tests, database rules on the emulator, iPhone build, the lesson, the first turns and a whole hand played on an iPhone and an iPad (simulators), App Store archive without signature, `Tools/preflight.sh` |
| `android.yml` | every pull request that touches the game | engine tests against the recordings of the Swift engine, online games between pretended phones, whole games played by touching the screen, a picture of every screen on five sizes with a search for cut-off texts and small buttons, lint, the shrunk release build played on Android 7 and 16 |
| `online.yml` | every pull request that touches online play | two real Android apps, and the iPhone app with the online code of the Android app, meet at one table: a random table with a whole hand, tables with a code, leaving, a phone that loses its connection or closes the app and comes back, reporting and blocking. They use Google's emulator of Firebase with `firestore.rules`; nothing may be refused, and both apps have to write the same kind of documents (`tests/online/documents.txt`) |
| `layout-qa.yml` | when the screens change | photographs of the table and the online screens on five iPhone and iPad sizes, in both languages (branch `ci-layout-qa`) |
| `screenshots.yml` | on demand | pictures for the App Store (branch `ci-store-screenshots`) |
| `release.yml`, `release-android.yml` | on demand, with your keys | the signed files for the stores |

## 14. Map of the files for the release

| Path | Purpose |
| --- | --- |
| `docs/RELEASE.md` | This guide |
| `docs/store/LISTING.md`, `PLAY_LISTING.md` | Every store text (TR/EN), length-checked |
| `docs/store/CONNECT_ANSWERS.md`, `PLAY_ANSWERS.md` | Answers to the questionnaires of both stores |
| `docs/store/PLAY_TEST.md` | Google's test with 12 people: message for them, questions, answers for the form |
| `docs/store/REVIEW_NOTES.md` | Text for Apple's reviewer |
| `docs/store/SCREENSHOTS.md` | Which pictures, which sizes, where they are |
| `docs/privacy.html`, `terms.html`, `support.html`, `index.html` | The web pages (GitHub Pages) |
| `App/PrivacyInfo.xcprivacy` | Apple's privacy manifest |
| `App/Services/AppLinks.swift`, `android/.../screens/Parts.kt` | The addresses the apps open |
| `Config/Amerikano.xcconfig` (+ your `Config/Local.xcconfig`) | Team, bundle ID, Google ids of the iPhone app |
| `android/keystore.properties`, `android/app/google-services.json` (yours, never in git) | Upload key and Firebase of the Android app |
| `firestore.rules`, `firestore.indexes.json`, `firebase.json`, `tests/rules/`, `tests/online/` | Rules of the database, clean-up, tests |
| `Tools/preflight.sh`, `Tools/preflight_android.py` | The final check before an upload |
