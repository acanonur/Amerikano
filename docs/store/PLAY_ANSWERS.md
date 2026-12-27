# Google Play: answers to the questionnaires

What to answer in Play Console so that it matches what the app really does. These are the answers for the code in this repository; if
you add ads, purchases, chat or analytics later, revisit every section. Google changes the wording now and then; the substance stays.

Most of it is on one page: Play Console → *Monitor and improve* → *Policy and programs* → **App content**.

## 1. Create the app

App name `Bir El Daha: Amerikano Küt` · Package name `com.amerikano.kut` (can never be changed) · Default language Turkish (tr-TR) ·
**Game** · **Free** (a free app can never be made paid later) · your contact email · accept the developer programme policies, the US
export laws and Play App Signing.

## 2. App content

| Form | Answer |
| --- | --- |
| **Privacy policy** | `https://acanonur.github.io/Amerikano/privacy.html` |
| **Ads** | No, the app contains no ads |
| **App access** | “All or some functionality is restricted” → add the instructions in section 3 below. (Everything against the computer works without signing in, only online play needs an account.) |
| **Content rating** | Category **Game**. Violence, fear, sexual content, language, drugs: **No**. Gambling with real money, simulated gambling, prizes: **No** (scores only, no chips, no bets). “Do users interact or exchange content?” → **Yes**: they see each other’s display names (the first name only, unless somebody types another one); there is no chat, no voice, no pictures. “Can users block / report?” → **Yes**, both. Shares location: **No**. Digital purchases: **No**. |
| **Target audience** | **18 and over** is the simplest true answer for a game made for adults and older people; 13–15 and 16–17 may be ticked too. Do **not** tick anything under 13: that brings the rules for children’s apps. “Could it appeal to children unintentionally?” → No. |
| **News app**, **COVID**, **Government app** | No |
| **Financial features** | “My app doesn’t provide any financial features” (everybody has to certify this) |
| **Health** | “My app does not have any health features” (everybody has to certify this) |
| **Advertising ID** | **No**, the app does not use it (it has no ads and no analytics) |
| **Data safety** | Section 4 |

## 3. App access: instructions for the reviewer (paste this)

```text
The app can be used completely without an account: tap "Misafir olarak oyna" / "Play as guest", then "Yeni Oyun" / "New Game".

Online play is optional and uses the phone's own Google account: tap "Online Oyna" / "Play Online" > "Google ile devam et" / "Continue with Google", then "Rastgele Masa Bul" / "Find a Random Table". Any Google account works. The table waits about 20 seconds; if nobody joins, computer players take the empty seats and the game starts, so one device is enough.

Deleting the account: Ayarlar / Settings > Hesap / Account > Hesabı sil / Delete account.
Reporting and blocking a player: "Bildir" / "Report" next to the name before the game, or Yardım / Help during the game.
```

## 4. Data safety

*Does your app collect or share any of the required user data types?* → **Yes** · *Is all of it encrypted in transit?* → **Yes** ·
*How do users create an account?* → **OAuth** (Google) · *Delete account URL* → `https://acanonur.github.io/Amerikano/support.html#delete` ·
*Can users ask to delete some data without deleting the account?* → No.

| Data type | Collected | Shared | Required? | Why |
| --- | --- | --- | --- | --- |
| Personal info → **Name** | Yes | No | Optional (only for online play) | App functionality, account management |
| Personal info → **Email address** | Yes | No | Optional | Account management |
| Personal info → **User IDs** | Yes | No | Optional | App functionality, account management, fraud prevention and security |
| App activity → **Other user-generated content** (moves at an online table, reports) | Yes | No | Optional | App functionality |

* None of it is processed only “ephemerally”.
* “Shared” is **No**: Google Firebase works for you as a service provider, and what the people at a table see of each other is shown
  because the player sits down there. Both are exceptions in Google’s definition.
* Everything else is **not collected**: location, contacts, photos, files, calendar, health, money, messages, web history, crash logs,
  diagnostics, device IDs. A guest who plays against the computer sends nothing at all.
* Firebase Authentication records IP addresses for security. Google’s form has no separate type for that; the privacy policy says it.

Sources: [Google’s guide to the form](https://support.google.com/googleplay/android-developer/answer/10787469),
[what Firebase collects](https://firebase.google.com/docs/android/play-data-disclosure).

## 5. What Google checks for games where people meet

[Google’s policy](https://support.google.com/googleplay/android-developer/answer/9876937) asks for four things, and the app has them: terms that must be accepted before signing in
(`terms.html`, linked on the sign-in screen), a way to **report** people, a way to **block** them (one button does both), and somebody who
acts on reports (you: `docs/RELEASE.md` §12).

## 6. Before you send it for review

* [ ] The app was tested by at least 12 people for 14 days without a break, if your account needs that (`docs/RELEASE.md` §9)
* [ ] Every form on *App content* is done
* [ ] Texts, icon, feature graphic and screenshots in Turkish and English
* [ ] The privacy, terms and support pages open in a browser and contain no `{{PLACEHOLDER}}`
* [ ] The fingerprints of all of Google’s own signing keys (a new app has three) are in Firebase (`docs/RELEASE.md` §4.6); otherwise signing in fails in the app from the store
