# App Store Connect: answers to the questionnaires

What to tick in App Store Connect so that it matches what the app really does. These are the answers for the code in this
repository; if you add ads, purchases, chat or analytics later, revisit every section.

> Apple changes the wording of these forms from time to time. The substance below stays valid; the exact question text may
> differ slightly.

---

## 1. App Information

| Field | Value |
| --- | --- |
| Name | `Bir El Daha: Amerikano Küt` (if taken, see `docs/RELEASE.md` §1) |
| Primary language | Turkish |
| Bundle ID | the one you registered (default `com.amerikano.kut`) |
| SKU | any private id, e.g. `birelDaha-ios-001` |
| Primary category | Games → Card (second subcategory: Board). **Not** Casino |
| Content rights | “Does your app contain, show or access third-party content?” → **No** |
| Made for Kids | **No** (do not select the Kids category) |
| Regulated medical device | **No** |
| License agreement | Leave Apple’s standard one. The app’s own terms (`terms.html`) are accepted on its sign-in screen |

## 2. Pricing and availability

* Price: **Free**, no in-app purchases, no subscriptions.
* Availability: all countries and regions, or Turkey only if you prefer to start small. Games in **China mainland**, **South
  Korea** and **Vietnam** can need local game licences or ratings that a hobby release does not have; the simplest choice is to
  untick those three (check Apple's current rules on the Age Ratings and Availability pages).
* A free app needs no tax or banking forms (those are only for paid apps and in-app purchases).

## 3. Age rating (new questionnaire, ratings 4+ / 9+ / 13+ / 16+ / 18+)

| Question | Answer | Why |
| --- | --- | --- |
| Parental controls / Age assurance | No | |
| Unrestricted web access | No | The app only opens its own terms, privacy and support pages in Safari. |
| Messaging and chat | **No** | There is no chat. |
| User-generated content | **Yes** | Strangers at a random table see each other’s display names. That is very little, but saying so is the safe answer: Google gets the same one, the app has everything Apple’s rule 1.2 asks for (terms, filter, report, block, contact), and [Apple lists it in the 4+ tier](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/), so the rating should stay at 4+. |
| Social media | **No** | No feed, no posts, no likes, no followers. |
| Advertising | No | |
| Shared location | No | |
| Profanity or crude humor, horror/fear, alcohol/tobacco/drugs, dating and relationships, sexual content or nudity, medical/wellness, all violence questions, guns/weapons | None / No | |
| Gambling (real money) | **No** | No betting, no money, no chips. |
| Simulated gambling | **No** | A card game with scores, no wagering. |
| Contests | None | Points inside one game only; no leaderboards, prizes or tournaments. |
| Loot boxes | No | |

Expected result: **4+**. (Some regions apply their own rules for card games; if Apple later asks, the answer is above: no betting
of any kind.)

## 4. App Privacy (the “nutrition label”)

*Data Used to Track You*: **None.** (No ads, no analytics, no data brokers. The app does not use App Tracking Transparency.)

*Data Linked to You* (collected only when the player signs in to play online; guests and offline play collect nothing):

| Data type (Apple’s name) | Collected | Used for | Linked to identity | Used for tracking |
| --- | --- | --- | --- | --- |
| Contact Info → **Name** | Yes | App Functionality | Yes | No |
| Contact Info → **Email Address** | Yes | App Functionality | Yes | No |
| Identifiers → **User ID** | Yes | App Functionality | Yes | No |
| User Content → **Gameplay Content** (moves at an online table, reports about a player) | Yes | App Functionality | Yes | No |

*Data Not Collected* (answer “No” to everything else): location, contacts, photos/videos, audio, health, financial,
browsing/search history, purchases, usage data, diagnostics, sensitive info, device ID/advertising ID.

The same declaration is built into the app in `App/PrivacyInfo.xcprivacy`. The Firebase and Google Sign-In SDKs ship their own
privacy manifests; Xcode merges them when you archive (Xcode → Product → Archive → Generate Privacy Report shows the result).

**Privacy Policy URL:** `https://acanonur.github.io/Amerikano/privacy.html` (see `docs/RELEASE.md` §3).

Version 1.0 ships with online play, so use the table above. Only if you ever ship a build **without** online play (no Firebase),
answer **Data Not Collected** for everything and delete the four
`NSPrivacyCollectedDataType` entries from `App/PrivacyInfo.xcprivacy`.

## 5. Export compliance (encryption)

* “Does your app use encryption?” → the app only uses the encryption built into iOS and standard HTTPS/TLS to talk to Firebase.
  This is **exempt**: answer that the app qualifies for the exemption / uses no non-exempt encryption.
* The app already sets `ITSAppUsesNonExemptEncryption = NO` in its Info.plist, so App Store Connect will not ask again for every
  build. You remain responsible for this declaration; if you ever add your own encryption, change it.

## 6. EU Digital Services Act: trader status

Apple requires every developer to declare whether they are a **trader** (someone acting for business, commercial or professional
purposes) before the app can be offered in the EU. Without a declaration the app is not available in the EU.

* Hobby app, free, no income: you can declare **“I am not a trader”**.
* If you act commercially: declare yourself a trader. Your address, phone number and email are then shown publicly on the EU
  product page; use a business address or a PO box if you do not want your home address there.

This is your decision, not something the code can answer.

## 7. Accessibility labels (optional, “Accessibility Nutrition Label”)

Only declare what you have checked on a real device. The app is designed for older players (large type, high contrast, no
timers offline, Reduce Motion respected) but has not been audited with VoiceOver in this repository. Candidates to verify first:
*Sufficient Contrast*, *Reduce Motion*, *Differentiate Without Color Alone* (suit symbols are always drawn next to the colours).
Skip *Larger Text* unless you test up to the largest accessibility sizes: the app deliberately caps text growth at 135 %.

## 8. App Review Information

See `docs/store/REVIEW_NOTES.md`. *Sign-in required*: **No**.

## 9. Version release

Choose **Manually release this version** for the first release so you can check the live listing before it goes public.

## 10. Before you press “Add for Review”

* [ ] Build selected (the one you uploaded and tested through TestFlight)
* [ ] Screenshots for the medium iPhone (6.3″) and the iPad (13″): Apple requires these two. The large iPhone (6.9″) as well, in Turkish and
  English if you added English
* [ ] All text fields from `docs/store/LISTING.md` filled in, with no `{{PLACEHOLDERS}}` left
* [ ] Privacy Policy, Support and terms pages open in a browser
* [ ] App Privacy published, age rating done, export compliance done, EU trader status done
* [ ] Review notes pasted, contact details filled in
