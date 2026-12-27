# Bir El Daha — Design Specification

**Status:** decided, and true for version 1.0 on iPhone, iPad and Android. When a decision changes, this document changes
with it. **Primary user:** emekli hanımlar, 60–80. Reading glasses, imprecise touch, no jargon, no time pressure.
Background: `docs/UX_AUDIT.md`, `amerikano_kut_kurallar.md`.

> **The one rule:** at every moment the screen answers *“Şimdi ne yapmalıyım?”* in one short Turkish
> sentence she can read from 40 cm, and the thing she must tap is the biggest, brightest thing on screen.
> **The second rule:** nothing irreversible happens without a second, deliberate tap, and everything
> reversible has a visible **Geri Al**.

---

## 0. Decisions at a glance

| Question | Decision |
|---|---|
| Game name | **Bir El Daha** (stores: `Bir El Daha: Amerikano Küt`) |
| Tagline (TR) | **“Bir el daha, bir çay daha.”** |
| Subtitle (EN) | **“Amerikano Küt card game”** |
| Platforms | iPhone and iPad (SwiftUI, iOS 16+), Android phones and tablets (Kotlin + Compose, Android 7+). Same screens, same words, same rules, same online tables. |
| Logo | Three fanned cards; the front card carries a tulip that is also an ince belli çay bardağı |
| Theme | One warm **light** theme on paper screens; the table is deep green felt. No dark mode in v1. |
| Currency / chips / betting | **Never.** Abstract points only (no gambling descriptor). |
| Ads | **None.** No ad SDK, no analytics. |
| Default card size | Normal (96 pt). Büyük 112, Çok Büyük 128. |
| Four-colour deck | Default **ON** |
| Game length | “Kaç el oynansın?” **4** (default) / 8 / the whole list. After the last hand: **“Bir El Daha”**. |
| Pace | Nothing waits on purpose. “Yavaş” (default) only gives time to *see* a move; a tap on the table hurries the computers. |
| Asked about a thrown card | Offline: only when the card helps her, or when she taps the pile; no clock. “Her seferinde sor” in Settings. Online: 8 s. |
| Undo | Unlimited local arrangement undo; full turn undo offline |
| Autosave | Every state change, offline games. “Devam Et” on Home. |
| Timers | None offline. Online: 180 s a turn among friends, 90 s at a random table, and twice 60 s more for whoever is doing something, without a question (§4.11). Only who does nothing is reminded. After a missed turn the next one has 30 s until the first move. Two missed turns: the computer plays the seat until she is back. |
| Random tables | 4 seats, 4 hands; the table waits 20 s (10 s more when somebody joins), then computers sit down |
| Strangers | Only names are visible, no chat. One button reports **and** blocks. Rude names are never shown (§4.11). |
| Sizes | A button is never lower than **48 pt on the glass**, also when the table is drawn smaller (§4.4). Lines of text grow with the letters of the phone, up to ×1.35. |
| Orientation | Phones portrait; tablets portrait + landscape. A tablet draws everything a third larger. |

---

## 1. Name, tagline, brand voice

### 1.1 The name

**Bir El Daha** — “one more hand”. It is what the target player actually says at the table at 17:30 when
the tea is finished. It is warm, it is spoken Turkish, it contains no gambling word (no *kasa*, *çip*,
*bahis*, *kumar*), it is trivially pronounceable, and it fits an App Store name field.

Rejected, and why: *Çaylı Küt / Demli Küt / Küt Sofrası* (“küt” alone is meaningless to a non-player and
looks like a typo in the store), *Amerikano Keyfi* (the abandoned 1.0-star competitor is literally called
“Amerikano Card Game”; we do not want to be mistaken for it), *Gün Eli / Komşu Eli* (narrows the audience
to one social ritual), *Sıra Sende* (generic, already used by quiz apps).

| Field | Value | Chars |
|---|---|---|
| App Store name | `Bir El Daha: Amerikano Küt` | 26 |
| App Store subtitle (TR) | `Küt ve seri oyunu — kolayca` | 27 |
| App Store subtitle (EN) | `Amerikano Küt card game` | 23 |
| `CFBundleDisplayName` | `Bir El Daha` (both languages) | 11 |
| Tagline (TR) | `Bir el daha, bir çay daha.` | |
| Tagline (EN) | `One more hand, one more tea.` | |

In-app the wordmark is always **Bir El Daha**, with `Amerikano · Küt` underneath it in a smaller weight on
Login and Home only, so an existing player recognises the game.

### 1.2 Voice

* Address the player with **siz**, always. (“Sıra sizde”, not “Sıra sende”.) The current code uses *sen*;
  it all changes.
* One idea per sentence. Max 9 words in the coach banner.
* Never name an app concept: no *stage*, *tray*, *grup*, *commit*, *meld*. Use *masaya aç*, *masadaki gruba
  ekle*, *açılış tepsisi*, *kart at*.
* Never blame. “Bu kartlar birlikte olmaz” — not “Geçersiz grup”. “Sorun değil, tekrar deneyebilirsiniz.”
* Never threaten: no countdowns offline, no “süre doldu”, no red.
* Emoji: only 🏆 on the game-over screen. Nowhere else. No 🤖 for bots — the word **Bilgisayar**.

---

## 2. Logo and app icon

### 2.1 Concept

**Üç kart, bir lale.** Three rounded playing cards fanned from a pivot below the mark. The centre card is
cream and carries a solid tulip. The tulip silhouette is deliberately the silhouette of an *ince belli
çay bardağı* — the same shape reads as a tulip (Turkish, warm, floral) and as a tea glass (the tagline).
Nothing else. Two colours plus a green accent. The silhouette (a fan of three cards) is readable at 60 px
even if the tulip melts into a red blob at that size, which is exactly the point.

### 2.2 Geometry — 1024 × 1024 grid

All coordinates are in a 1024-unit canvas; `LogoView(size:)` scales by `size / 1024`.

**Card rect (identical for all three cards)**
```
rect  = (x: 352, y: 300, w: 320, h: 460)        // unrotated, this is the FRONT card
radius = 40
```

**Fan transform** — all three cards are the same rect rotated about a pivot *below* the mark:
```
pivot = (512, 820)            // UnitPoint(x: 0.5000, y: 0.8008)
back-left   : rotate −20°
back-right  : rotate +20°
front       : rotate   0°
draw order  : back-left, back-right, front
```
Resulting bounding box ≈ `x 184…840, y 277…818`.

**Fills and strokes**
| Element | Fill | Stroke |
|---|---|---|
| back-left, back-right | `#8E2436` burgundy | `#FFF6E7` cream, 12 units, inside |
| front card | `#FFF6E7` cream | `#8E2436` burgundy, 12 units, inside |
| tulip petals | `#B31E32` | none |
| stem + leaves | `#2E6B4B` | none |

**Tulip path** (canvas coordinates, inside the front card):
```
move   (512, 628)                                   // base of the cup
curve  to (424, 428)  c1 (444, 600)  c2 (410, 510)  // left flank of the glass/cup
line   to (436, 376)  via quad c (420, 402)         // left petal tip
quad   to (474, 450)  c (456, 428)                  // notch
quad   to (512, 352)  c (486, 380)                  // centre petal tip
quad   to (550, 450)  c (538, 380)                  // notch
quad   to (588, 376)  c (568, 428)                  // right petal tip
quad   to (600, 428)  c (604, 402)
curve  to (512, 628)  c1 (614, 510)  c2 (580, 600)  // right flank, close
```
```
stem      : line (512, 628) → (512, 700), width 16, round cap, #2E6B4B
left leaf : move (508, 698) quad → (508, 654) c (428, 660) ; quad → (508, 698) c (470, 674)
right leaf: mirror of left leaf about x = 512
```

### 2.3 Monochrome variant

`LogoView(size:style: .mono(ink:paper:))`:
* back-left and back-right: filled `ink`.
* front card: filled `ink`, **tulip subtracted** (`.evenOdd` on a path that contains card + tulip), so the
  tulip appears in `paper`.
* front card additionally stroked with `paper` at 22 units so it separates from the back cards.
* Nothing else is drawn; stem and leaves are omitted in mono (too thin at 60 px).

### 2.4 App icon

Full-bleed, no transparency, no rounded corners baked in.
```
background : linear gradient, top #8E2436 → bottom #5C1420, top-leading → bottom-trailing
mark       : LogoView(.full), scaled 1.15 about the canvas centre, centred at (512, 496)
```
The back cards are burgundy on a burgundy field; their 12-unit cream stroke is what separates them.
Verify at 60 px, 40 px and 29 px before shipping: the fan silhouette must survive; the tulip may blur.

### 2.5 In-app usage

| Place | Form | Size |
|---|---|---|
| Login | `LogoView(size: 160)` + `Wordmark` | 160 |
| Home header | five fanned cards on felt + wordmark 40 pt (§4.2) | — |
| Game top bar | none (space is for the hand) | — |
| Tutorial / Rules headers | `LogoView(size: 44)` | 44 |

---

## 3. Visual system

### 3.1 Palette

All values are literal hex. **No text is ever drawn with `.opacity()`** — hierarchy comes from size and
weight. Contrast ratios below are computed against the stated background.

**Paper (all screens except the table)**
| Token | Hex | Use | Contrast |
|---|---|---|---|
| `canvas` | `#FFF7EC` | app background | — |
| `canvasDeep` | `#F6E7D2` | grouped rows, inset wells | — |
| `surface` | `#FFFFFF` | panels, sheets, cards | — |
| `ink` | `#1A1614` | all primary text | **16.9 : 1** on canvas |
| `inkSoft` | `#4A423C` | secondary text (never below 18 pt) | **9.3 : 1** on canvas |
| `line` | `#DCC9AE` | hairlines, dividers, unfilled borders | decorative |

**Brand**
| Token | Hex | Use | Contrast |
|---|---|---|---|
| `primary` | `#8E2436` | primary buttons, brand | white on it **8.6 : 1** |
| `primaryPressed` | `#74192B` | pressed state | — |
| `onPrimary` | `#FFFFFF` | text on primary | — |
| `accent` | `#E6A62C` | “hazır / sıra sizde” highlight, badges | ink on it **9.9 : 1** |
| `onAccent` | `#1A1614` | text on accent | — |
| `success` | `#10663A` | legal targets, “tamam” | **7.0 : 1** on white |
| `warning` | `#8A4B00` | “bir kart eksik” | **6.8 : 1** on white |
| `danger` | `#A31220` | Masadan ayrıl, Hesabı sil (text/border only, never a big red fill) | **7.9 : 1** on white |

**Table**
| Token | Hex | Use | Contrast |
|---|---|---|---|
| `felt` | `#2A6145` | table background; the clock and battery of the phone are white above it, dark on every other page | white on it **7.3 : 1** |
| `feltDeep` | `#1F4A35` | hand rail, piles well | white on it **10.1 : 1** |
| `feltEdge` | `#17382A` | separators on felt | decorative |
| `onFelt` | `#FFFFFF` | every piece of text on felt | — |

**Cards**
| Token | Hex |
|---|---|
| `cardFace` | `#FFFFFF` |
| `cardInk` | `#111111` |
| `cardBack` | `#8E2436` + cream lattice, radius as card |
| `cardEdge` | `#3A2E24` 1.5 pt (2.5 pt at Büyük+) |

**Suit colours** — four-colour deck (default ON), all ≥ 7 : 1 on `cardFace`:
| Suit | 4-colour | 2-colour |
|---|---|---|
| ♠ Maça | `#111111` (18.9:1) | `#111111` |
| ♥ Kupa | `#A80D26` (7.6:1) | `#A80D26` |
| ♣ Sinek | `#10663A` (7.0:1) | `#111111` |
| ♦ Karo | `#0B4FA8` (7.8:1) | `#A80D26` |

Joker: `#6A2E86` glyph, no emoji. Draw a small crown + star mark, never `🃏` (renders inconsistently).

**State is never colour-only.** Legal lay-off target = `success` 4 pt border **and** a “+” badge. Active
player = `accent` ring **and** the word “oynuyor” until the first move. Selected card = lifted 24 pt **and**
`accent` 4 pt border. Selected option = gold fill, dark border **and** a tick in the corner.

### 3.2 Typography

iPhone: system font, `.rounded` design. Android: Nunito with the four suits added (`Tools/add_suits_to_font.py`), so both look
alike. Letters follow the text size of the phone up to ×1.35; every fixed line height (`Theme.letters`)
grows by the same factor, so nothing is cut off. A word is never broken in the middle; it gets smaller first. Card sizes do **not** follow Dynamic Type — they follow the `cardScale` setting.

| Token | Size / weight | Use |
|---|---|---|
| `display` | 40 bold | wordmark, game-over |
| `title` | 30 bold | screen titles |
| `headline` | 26 semibold | **coach banner**, section headers |
| `body` | 20 regular | all body text — the floor |
| `bodyStrong` | 20 semibold | emphasised body |
| `button` | 22 semibold | secondary/quiet buttons |
| `buttonLarge` | 24 semibold | primary buttons |
| `label` | 18 semibold | chips, opponent names, badges |
| `number` | 22 semibold monospacedDigit | scores |
| `small` | 17 regular | absolute floor, decorative only |

Card indices scale with card width: rank `0.36 × w` bold rounded, suit glyph `0.28 × w`, centre figure
`0.50 × w`. At 96 pt this is a 34.6 pt rank — readable when 35 pt of the card is showing (the 10 is narrower for that reason, §3.5).

### 3.3 Spacing, radii, metrics

```
spacing : xs 4 · s 8 · m 12 · l 16 · xl 24 · xxl 32        gutter = 16
radius  : chip 14 · button 18 · panel 20 · tray 24 · card = 0.10 × cardWidth
shadow  : y 2, blur 6, black 12 %   (cards: y 3, blur 8, black 18 %); under the shape alone, never around the words on it
```

| Metric | Value |
|---|---|
| `minTap` | 56 |
| `buttonPrimary` height | 68 |
| `buttonSecondary` height | 60 |
| `buttonQuiet` height | 56 |
| gap between adjacent targets | ≥ 8 |
| coach banner | 104 × letters |
| pile card width | 80 |
| `meldCardWidth` | 64 (Büyük 72, Çok Büyük 80) |
| tray card width | 84 / 96 / 108 |
| button on the glass, whatever the scale of the table | ≥ 48 |
| hand card width | 96 / 112 / 128 |

### 3.4 Button styles

| Style | Fill | Text | Height | Notes |
|---|---|---|---|---|
| `.primary` | `primary` | `onPrimary` 24 | 68 | full width, one per screen region |
| `.ready` | `accent` | `onAccent` 24 | 68 | only for “Açılışı göster” / “Masaya aç” |
| `.secondary` | `surface` | `primary` 22, 2.5 pt `primary` border | 60 | |
| `.quiet` | `canvasDeep` | `ink` 22 | 56 | toolbar buttons |
| `.onFelt` | `#FFFFFF` | `ink` 22 | 60 | buttons that sit on the felt |
| `.destructiveText` | clear | `danger` 22, 2 pt border | 56 | Masadan ayrıl, Hesabı sil |

Pressed: fill → `primaryPressed` or 92 % scale on `.quiet`. Disabled buttons are **never** shown; a button
that cannot be used is replaced by an explanatory line in the coach banner.

**Questions and messages** open in our own box in the middle of the screen (`question`, `message`; Android `AppDialog`): title 26, text 20,
the buttons below each other, and “no” is always one of them. The boxes of the system are not used: their letters are small, and in
some places they leave out the button for “no”. A tap beside a question means “no” as well. A message with one button (“Masa kapandı”)
can come while she is just touching something else: only its button closes it, and in its first 0.7 s it takes no touch, so she cannot
miss it. The same moment goes for the result of a hand, which comes up by itself too.

**Tapping twice.** Many people tap everything twice, as they have learned with a mouse, and a trembling finger touches the glass again. The
second tap would take back the first (a card is picked and put down again) or press what has come up in its place. So a tap at the
place of the last one only counts after 0.4 s (`SecondTap` in both apps). What is meant to be tapped several times in a row takes
every tap: `Sola` and `Sağa`, `+` and `−`, the card beside the last one, a line of text.

### 3.5 Card design

```
┌───────────┐   corner index: rank over suit, top-left, 0.36w / 0.28w
│ 7         │   inset 0.08w from the top-left corner
│ ♥         │   centre: large suit glyph 0.50w (figure cards: letter + suit)
│           │
│     ♥     │   face: cardFace, 1.5 pt cardEdge border, radius 0.10w
│           │   selected: lift 24 pt, accent 4 pt border, shadow doubles
│           │   legal target: success 4 pt border + “+” badge top-right
└───────────┘   in tray: "tepside" ribbon across the bottom — NEVER dimmed
```
* No bottom-right mirrored index (it is always covered in a fan and costs legibility).
* The **10** is drawn narrower than the other signs, as on printed cards. It ends at 0.35 w, and a card in the hand shows at least
  0.36 w: at full width the next card would cover the 0, and a 10 would read as a 1.
* Face-down: `cardBack` with a cream lattice of 3 diagonals each way; no logo (it muddies at 64 pt).
* The old `dimmed` opacity-0.45 treatment is removed everywhere. Cards never fade.

### 3.6 Motion and feedback

She must be able to follow what the others do without reading a log. So **every public move is a card that travels** from one
place to another: pile → plate of the player, plate → pile, hand → table. One card takes 0.36 s × speed; its sound comes when it
lands. What somebody did last stays written on their plate: “yerden aldı 9♣”, where there is less room “aldı 9♣” or “aldı”. A name is
not cut there: when one does not fit beside the number of cards (four others on a phone, a long name), all names get a line of their
own and the number stands in the last line.

| Event | Motion | Sound | Haptic |
|---|---|---|---|
| Card drawn | flies pile → player, or into her own hand | slide | — |
| Card thrown | flies to the pile | place | medium (her own) |
| Open, new group, lay-off | cards fly to their place on the table | “opened” / place | medium (her own) |
| Her turn begins | the banner turns gold | two soft notes | success |
| She is asked about a card | the question takes the deck’s place | one note | medium |
| Tap, sort, undo | cards slide to their place | tick | light |
| Hand won by her | result panel; suit signs fall for four seconds, behind it, so they never cover her points | short melody | success |
| Something that is not possible | **no motion, no sound**; the coach banner explains | — | — |

The sounds are made by `Tools/make_sounds.py`, respect the silent switch and never stop other music. `Reduce Motion` (on Android:
animations off) → nothing flies. While she hurries the computers, nothing flies either.

---

## 4. Screens

Layout is described for iPhone portrait 393 × 852 (the 375 × 667 case is called out where it differs).
Every screen: 16 pt gutters, content never horizontally scrolls.

### 4.1 Login

```
              [ LogoView 160 ]
              Bir El Daha              display 40, primary
              Amerikano · Küt          body 20, inkSoft
              Bir el daha, bir çay daha  body 20, inkSoft

   [  Apple ile devam et   ]           system button, 68 pt
   [ G Google ile devam et ]           Google's own look (see below), 60 pt
   ──────────  ya da  ──────────
   [ Adınız                ]           text field, 60 pt, body 20
   [  Misafir olarak oyna  ]           .quiet, 60 pt
   Misafirken bilgisayara karşı oynayabilirsiniz.   body 20, inkSoft, centred
   Devam ederek Kullanım Koşulları’nı ve Gizlilik Politikası’nı kabul edersiniz.
   Kullanım Koşulları   Gizlilik Politikası         two links, each as high as a finger
```
Background `canvas`. No felt here — this is a paper screen.
* Android has Google only. Without the owner’s online service there are no sign-in buttons at all, and the guest button is the big one.
* Google’s button follows [Google’s rules](https://developers.google.com/identity/branding-guidelines), not our palette: the “G” in its own
  colours on white, frame `#747775`, letters `#1F1F1F` in the phone’s own font. The sign is drawn from the file Google offers there; its colours
  and proportions stay as they are.
* The keyboard opens only when the name is touched, and the guest button stays in sight above it.
* The terms are in sight before she signs in. On a low screen (iPhone SE), or with large letters, the logo is therefore smaller, and on the
  iPhone, which has two sign-in buttons, it stands beside the name.

### 4.2 Home

```
┌─────────────────────────────────────────┐
│ (A) Ayla                     ⋯          │  profile row, surface panel
├─────────────────────────────────────────┤
│ ░░░░░░░  A K ★ Q J  ░░░░░░░░░░░░░░░░░░ │  felt panel: five fanned cards,
│ ░░░░░░   Bir El Daha   ░░░░░░░░░░░░░░░ │  wordmark 40, tagline
│ ░░ Bir el daha, bir çay daha ░░░░░░░░░ │
├─────────────────────────────────────────┤
│ [ Devam Et · 3. el · 1 üçlü küt + …   ] │  .ready — only if a save exists
│ [ Yeni Oyun ]  Bilgisayara karşı         │  .primary, or .secondary under “Devam Et”
│ [ Online Oyna ]                          │  .secondary, only when online play is set up
│ [ Nasıl Oynanır ] [ Ayarlar ]            │  .quiet
│ Kartlar her elde rastgele dağıtılır.     │
│ Bilgisayar sizin kartlarınızı görmez.    │
└─────────────────────────────────────────┘
```
* On a small phone the fan of cards is smaller, so that every button is in sight without scrolling, also with “Devam Et”.
* The fairness sentence is permanent on Home. It is the cheapest defence against the #2 one-star cause.
* The button next to the name: a guest gets a pencil that leads straight to “Adı değiştir” (there is nothing to sign out of); with an
  account it is a `⋯` menu: “Adı değiştir”, “Çıkış yap”, “Hesabı sil”.
* If a saved game exists, **Devam Et** is the top, gold, biggest button, and **Yeni Oyun** asks for
  confirmation — two-step, because it is destructive.
* While she still sits at an online table, **Online Oyna** is **Masaya Dön** (“Online masanız hâlâ açık”) and the only gold button.
  It takes the same place, so nothing moves away under her finger when the answer of the server arrives a moment later (§4.11).

### 4.3 New game setup

One screen, three questions, all answered already (with her last answers).
```
Yeni Oyun                                  title 30
Kaç kişi oynayacak?                        [ 3 kişi ] [ 4 kişi ✓ ] [ 5 kişi ]
Bilgisayar ne kadar zorlu olsun?           [ Kolay ] [ Orta ✓ ] [ Zor ]
   Çoğu oyuncu için uygun.                 one line about the selection
Kaç el oynansın?                           [ Kısa 4 el ✓ ] [ Orta 8 el ] [ Uzun 16 el ]
[ Gelişmiş ayarlar          ⌄ ]            collapsed: rule list, order, taking out of turn, penalties
[      Oyuna Başla      ]                  .primary, pinned to the bottom
```
* A selected option is gold with a dark border and a tick in its upper right corner, where it takes no room from the word.
* Choices and buttons side by side are all as high as the highest of them.
* Short games deal hands from the whole list that get harder one by one, and the last one is the finale of the list.
* The first game ever starts at **Kolay** and offers the tutorial.
* How strong the computers are was measured with simulated games, not guessed: an ordinary player wins about 42 % of 4-hand games
  against three “Kolay” computers, 32 % against “Orta”, 16 % against “Zor”; 25 % would be even. `PlayabilityTests` keeps the order.
* What is unfolded under “Gelişmiş ayarlar” rolls into sight; otherwise a tap at the lower edge seems to do nothing.

### 4.4 Game table — the spine

```
[Çık]            El 1 / 4             [ ? Yardım ]     button
Bu el: 1 üçlü küt + 1 üçlü seri                        28   (online: the code of the table under it, 22)
┌ Ayşe    ▮13 ┐ ┌ Mehmet  ▮7 ┐ ┌ Zeynep ▮13 ┐          60 or 90: the players
│ attı 10♥    │ │ attı 4♥    │ │ attı 6♠    │
┌──────────────────────────────────────────┐
│ Mehmet’in grupları   [3 3 3] [5 6 7]     │           the only flexible part: 64 … rest
└──────────────────────────────────────────┘
┌ ★ Sıra sizde. Bir kart çekin.            ┐           104: COACH BANNER, two lines and three steps
└   (Çek) › (Aç / İşle) › (At)             ┘
┌──────────────────┐ ┌──────────────────┐
│   Desteden çek   │ │   Yerden al (8♠) │             190: STAGE while somebody draws, 76 while she plays
└──────────────────┘ └──────────────────┘
[ Sırala ⌄ ] [ Otomatik Diz ] [ Geri Al ] [ İpucu ]    button (two rows on narrow phones)
ELİNİZ (13 kart)
 ▯▯▯▯▯▯▯                                               the hand, up to three rows
 ▯▯▯▯▯▯▯
```

**Everything fits, nothing scrolls away, nothing jumps.**
1. The table is laid out for the worst case: 15 cards in her hand at 85 %, low plates, two lines of short groups. If that does not
   fit, the whole table is drawn smaller in steps of 4 %, down to 56 % (Pro Max 0.96, iPhone Air 0.92, iPhone 16e 0.84, SE 0.72).
2. Buttons do not get smaller with it: `button = max(56, 48 / scale)`.
3. Her cards and the plates keep one size during her whole turn; they are worked out for the draw, the moment that needs the most
   room (hand 100 / 95 / 90 / 85 %, then low plates). Only the groups in between grow and shrink.
4. All heights with text in them are multiplied with the size of the letters. Below 420 pt × letters the tools take two rows.
5. The table is at most 720 pt wide.

**Players** (`PlayerPlate`). Name, number of cards as a small card and a number, “açtı” with a tick, and **what they did last** with
the card (“attı 9♣”, “desteden çekti”). The one whose turn it is has a gold ring. Computers say **Bilgisayar** until their first
move — never an emoji. With a long name, or four others on a phone, every name gets the whole first line; on low plates the number of
cards then stands beside the card that was thrown, without the word “attı” on any of them. All plates keep their lines on one level, and
a little card that finds too little room gets smaller as a whole: its suit sign is never squeezed.

**Groups on the table.** All of them are in sight at all times, because they are what she decides by: is this card of any use to me?
They stand in the order of the players, beginning with her. How they look depends on the room:

| There is room for | The groups |
|---|---|
| all whole cards | Sorted by owner (“Sizin gruplarınız” / “Ayşe’nin grupları”), each on a plate with its name in plain Turkish. |
| all small cards (`SmallCards`) | White cards with a large number over the suit, two to four rows of them. With few groups the numbers are as large as in her hand (34 pt), with many never less than 21. A long run shows all its cards as long as no card has to get smaller for it. After that the cards in the middle of a run of five or more only show their edge; its ends, where cards can be added, and its jokers can be read. |
| neither (`MiniGroups`) | In short, see below: a crowded table while the others play. |

While nobody has opened, the empty table shows what this hand asks for as pictures, and in the one hand that is won by opening first
(three sets of four, §4.10) that rule. The pictures never stand there without their sentence: they would look like groups that somebody
has put down. Where there is no room for both, the sentence stands alone. Nothing scrolls. When a card of hers is
selected, every group that takes it gets a gold frame and a “+”; only these are buttons, at least 48 high on the glass. A tap anywhere
else on the small cards opens all groups with whole cards. The table keeps its height, so nothing below it moves.

Measured over 60 games of four hands: in her turn there is room for whole cards in 15 to 32 % of the positions and for small cards in
nearly all others. With whole cards only, some groups were out of sight in four of five positions.

```
┌──────────────────────────────────────────┐
│ [3♥♠♦] [567♠] [K♠♦♣♥] [+ 3…9♦]         › │   in short: a set names its number once, a run its suit
│ [10JQ♥] [8★♣]  2 grup daha               │   the group with the “+” takes the card she has picked
└──────────────────────────────────────────┘
```

White labels with the letters of the cards in their colours, 17 pt or as much larger as there is room (up to 30). A run of five or
more says where it begins and where it ends. What does not fit is counted (“2 grup daha”), but never a group that takes her card. The
whole strip is one button that opens all groups with whole cards. Played by the computers, the first hand has up to nine groups in
most rounds; eight fit on a phone of 360 × 800.

**Coach banner.** The most important element. Gold when it is her turn, white when it is not. One sentence, at most two lines, and
the three steps `Çek › Aç / İşle › At`. It says how far she is (“Açmak için 2 kart eksik”), what she could do, and what is not
possible and why. When it can be pressed it has an arrow. It is an accessibility live region.
With one card left it says that this card wins the hand (“Son kartınız! Atın ve eli bitirin.”), also when it is a joker: then the
points of the others count twice, so it does not ask whether she is sure, as it does before.

**Stage** — the only place with something to press:

| Moment | Content | Height |
|---|---|---|
| Her draw | two gold tiles: `Desteden çek` with the number of cards left, `Yerden al (7♥)` with who threw it | 190 |
| Her draw, deck empty | The thrown cards are the next deck, twice in a hand. The tile counts them already; in one of five games it said “0 kart kaldı”, as if she could not draw. With really nothing left (1 to 4 % of the hard hands) it says `Eli bitir`, because that is what it does. | 190 |
| Somebody else’s turn | the same two tiles, dark. She may tap the thrown card to ask for it. | 190 |
| Asked for a thrown card | `Kartı al` / `İstemiyorum` take the place of the deck and fill it, the card stays where it is; online with a ring of 8 s. What it costs is on the button that takes it (“Fazladan 1 kart çekersiniz”), how often she still may is under the question in the banner. | 190 |
| Her play, groups ready | `Açılışı göster` / `Yeni grubu göster` + `Kendim dizeyim` | 76 |
| Her play, card selected | `7♥ kartını at` + `Vazgeç` | 76 |
| Her play, otherwise | deck and pile, small | 76 |

**Discard is two taps, always.** Tap the card (it lifts) → the button names it → tap the button.

**Who gets a thrown card.** The person in turn first. If they draw from the deck, the others may have it for one more card from the
deck, the nearest first. Computers wait until she has decided. Offline there is no clock.

**Opening tray** (`OpeningTrayView`) opens over the table, never over the hand:
```
Açılış Tepsisi                                  [ Kapat ]
Bu el için gereken:
(✓ üçlü küt) (○ üçlü seri)
┌ 1. grup ────────────┐ ┌ 2. grup ────────────┐
│ [7♠][7♥][7♣]        │ │ [4♦]                │
│ ✓ üçlü küt          │ │ eksik kart var      │
└─────────────────────┘ └─────────────────────┘
[         Masaya aç          ] [ Yardım et ]     always in sight, below the plates
üçlü seri eksik                                  the reason, in words
```
A tapped card goes to the plate **where it fits** (`TrayRules`), or starts a new one; she never has to choose a plate first, but she
can. Cards stay in the hand with a gold “tepside” ribbon. The guided path takes two taps: “Açılışı göster”, “Masaya aç”.
**Nothing goes to the table by itself.** After opening, the same tray puts down further groups (“Yeni Grup”); once a group is
complete, `Bir grup daha ekle` stands where `Yardım et` was. Arabitiş: “Tüm
kartlarınız gruplara girmeli, en fazla 1 kart atabilirsiniz.”

**Lay-off.** Select a card → groups that take it light up → tap the group. Two possibilities ⇒ a panel with **two pictures**.
Joker swap is always announced in the banner.

**Leaving.** `Çık` asks once and says that the game is saved. Android’s back gesture closes the tray first, then asks the same.
`? Yardım`: what this hand needs, how to play, points, rules, tutorial; online also “Oyuncuyu bildir ve engelle”.

**Panels** (`SheetPanel`: help, what this hand needs, points, all groups, front or back) are drawn by the app in both apps: in the
middle of the dimmed table, as high as what is in them, the title at the left and `Kapat` always at the right of it. VoiceOver and
TalkBack read the panel (or the question) and not what lies behind it. No system sheets over the table: they open half-way, are closed
with a swipe nobody explains, and the script that plays the app could not read what was in them.

### 4.5 Hand area

See §5. Visual: `feltDeep` rail, rounded 20, 8 pt inset, “ELİNİZ (13 kart)” above the cards. The tools are above the header, far from
the cards: `Sırala ⌄`, `Otomatik Diz`, `Geri Al`, `İpucu` — four quiet buttons with words, two rows of two on narrow phones. While a
card is selected the first two become `← Sola taşı` / `Sağa taşı →`.

### 4.6 Result (end of hand)

A panel over the table, after the last card has landed. **No auto-advance, ever.**
```
(A)  El bitti
     Ayşe eli bitirdi
( Jokerle bitti — puanlar iki katı )             only when it applies; “Başka açan olmadı — puanlar iki katı”
                                 Bu el   Toplam
Ayşe      önde                      +0       42   sorted by the total, the leader in gold
Mehmet    açamadı +100            +248      248
Siz       açamadı +100            +254      271
[      Sonraki El      ]                         what the next hand needs is part of the button, so it is
[   3. el · 3 üçlü seri ]                         in sight on the smallest phone too
[    Puan Tablosu      ]
```
When the deck ran out, nobody has finished the hand. Then it says “Ayşe eli kazandı”, and below it why: the smallest hand wins.
Online, everybody but the host reads “Masa sahibinin devam etmesi bekleniyor…” instead of the button.
Game over: the winner, the ranking with hands won (“En düşük puan kazanır” stands in the line of the column title), then
**`Bir El Daha`** (one more hand with the same people, the points go on), `Yeniden Oyna`, `Ana Sayfa`, `Puan Tablosu`.
**Everybody's row is in sight on the smallest phone, also with five players**: a row is 50 high and its note always one line. Where
that is still too high, the panel gets tighter: one line for the title, no margin inside the rows, and
`Puan Tablosu` stands beside the main button instead of below it. Where large letters do not let even that fit, the panel looks as
usual and the list scrolls to her own row by itself. The picture tests complain when a row is out of sight.

### 4.7 Scoreboard

```
Puan Tablosu                               title 30
En düşük puan kazanır                      body 20 inkSoft

El    Siz    Ayşe   Mehmet  Zeynep         header row, label 18; the first column is narrow, the names get the room
1.     12      0      34      22           60 pt rows, number 22
2.    100     18       0      45           tap a row → that hand in detail
┌─────────────────────────────────┐
│ Toplam                          │        bold, accent background; the word stands above the totals
│     112     18      34      67  │
└─────────────────────────────────┘
```
When a name is wider than its column (five at the table, large letters), every second name stands a line higher, with a thin line down
to its numbers; so a name may be as wide as two columns.

One hand in detail: contract name in plain words, who finished, the multiplier **in words** (“Jokerle
bitti — puanlar iki katı”), each player’s remaining cards as real card pictures, and the +100 penalty
shown as its own line. This is the feature the standalone scoreboard apps exist for; it must be perfect.

### 4.8 Settings

Paper screen, every question in its own panel, every answer a word on a button.
```
Kart boyutu             [ Normal ✓ ] [ Büyük ] [ Çok Büyük ]        two sample cards at the chosen size
Dört renkli deste       [ Evet ✓ ] [ Hayır ]                        four sample cards; which suit has which colour
Oyun hızı               [ Yavaş ✓ ] [ Normal ] [ Hızlı ]            Yavaş: bilgisayar düşünürken acele etmez.
Ortadan alma sorusu     [ İşime yararsa sor ✓ ] [ Her seferinde sor ]
Dil                     [ Telefon dili ✓ ] [ Türkçe ] [ English ]
Sesler                  [ Evet ✓ ] [ Hayır ]
Titreşim                [ Evet ✓ ] [ Hayır ]
Engellenen oyuncular    Ahmet  [ Engeli kaldır ]                    only when there is somebody
Hesap                   who is signed in · [ Hesabı sil ]           only with an account

[ Oyunu baştan anlat ] [ Kurallar ]                                 tutorial and rules
[ Kullanım Koşulları ] [ Gizlilik Politikası ] [ Destek ve iletişim ]    web pages
Kartlar her elde rastgele dağıtılır. Bilgisayar sizin kartlarınızı görmez.
Sürüm 1.0
```

### 4.9 Interactive tutorial

A real game on a prepared deal (`Tutorial.lessonState`), 7 steps, one concept each. It opens by itself before the first game and is
drawn with the parts of the real table (piles, coach banner, hand, groups), so nothing looks different when she plays. The tray takes
the place of everything above her cards, as it does at the table. Dimmed backdrop with a spotlight cut-out around the element in question, a `surface` bubble with one or two short sentences (body 20)
and up to two buttons: `Devam` (.primary 68) and `Anlatımı geç` (.quiet 56). The tutorial never plays for her. The deck and the pile are
prepared, so the card she takes is the one she saw.

**She can never be stuck.** Steps that only show something (1, 2, 5) have `Devam` from the start; every other step says exactly what to
tap. Once she has done it, the light goes to what came of it, one sentence says so, and `Devam` appears. (Before, step 1 showed nothing but “Geç” until she had touched a card, and nobody told her
so.) In step 5 the gold banner itself leads straight to step 6.

| # | Spotlight | Copy (TR) | Goes on with |
|---|---|---|---|
| 1 | hand | “Bunlar sizin kartlarınız. İstediğiniz zaman parmağınızla sürükleyip yerlerini değiştirebilirsiniz.” | Devam |
| 2 | goal line | “Her elin bir hedefi var. Bu elde bir üçlü küt (üç aynı sayı) ve bir üçlü seri (aynı işaretten sıralı üç kart) gerekiyor.” | Devam |
| 3 | deck + discard | “Sıra sizde. Önce bir kart çekin: kapalı desteye ya da yerdeki karta dokunun.” | drawing |
| | then her hand, the new card in a frame | “Güzel! Çektiğiniz kart elinize eklendi, en sonda duruyor.” | Devam |
| 4 | Otomatik Diz | “Kartlarınızı sizin yerinize dizebilirim. ‘Otomatik Diz’ düğmesine dokunun.” | the button |
| | then her hand | “Güzel! Kartlarınız gruplandı. Her grubun adı altında yazıyor.” | Devam |
| 5 | coach banner | “Açılışınız hazır olunca burada yazar. Gruplarınızı görmek için buraya dokunun.” | the banner, or Devam |
| 6 | tray | “Gruplarınız burada hazır. Kartları masaya koymak için ‘Masaya aç’ düğmesine dokunun.” | Masaya aç |
| | then her groups on the table | “Açtınız! Gruplarınız artık masada, herkes görüyor.” | Devam |
| 7 | hand + stage | “Son olarak bir karta dokunun ve düğmeyle atın. Sonra sıra diğer oyuncuya geçer. Hepsi bu kadar!” | throwing a card |

Skippable at every step; re-openable from Settings and from the in-game `?`. On finish set
`hasSeenTutorial = true` and offer “Gerçek oyuna başla”.

### 4.10 Rules reference

Scrollable paper screen, sections as cards with **real card pictures**, body 20 throughout, no `List` of
raw sentences:
1. Oyunun amacı (2 sentences + the “en düşük puan kazanır” line)
2. Küt nedir? (picture: 7♠ 7♥ 7♣)
3. Seri nedir? (picture: 4♦ 5♦ 6♦)
4. Çift nedir? (masadaki bir çifte işareti farklı üçüncü bir kart eklenince küt olur)
5. Bir tur nasıl geçer? (Çek → Aç/İşle → At diagram, the same three chips as the coach banner; what happens when the deck runs out)
6. Açmak (ilk turda açılamaz; ilk açılışta joker yok; “üç dörtlü küt” isteyen eli ilk açan kazanır)
7. İşlemek (açtıktan 1 tur sonra)
8. Açtıktan sonra yeni küt ve seri de açılabilir (sonraki turlarda)
9. Ortadan almak (+1 kart, el başına en fazla 4)
10. Joker (25 puan; masadaki jokeri gerçek kartla değiştirebilirsiniz)
11. Puanlar (As 11, J/Q/K 10, joker 25, açamayan +100, jokerle bitişte iki katı)
12. El listesi (the chosen rule set’s hands, numbered, plain names)

**Every hand can be won.** “Altı çift” and “üç dörtlü küt” take twelve cards. One card was left, and neither a pair nor a full set of
four took it: everybody had opened, and the hand went on for 42 rounds until the deck had run out three times. Now a pair grows into a
set like any group on the table, which ends “altı çift” after about five rounds, and full sets, which really take nothing, are won by
the first to open. `PlayabilityTests.testEveryContractCanBeFinished` plays every hand of all four lists.

### 4.11 Playing online

```
Online Oyun     [ Rastgele Masa Bul ]            strangers; computers take the empty seats
                [ Arkadaşlarla Masa Kur ]        opens the rules and [ Masayı Kur ]; then a code of five letters to send
                [ Kodla Katıl ]
Rastgele Masa   Oyuncular aranıyor · Oyun 14 saniye içinde başlıyor · [ Hemen Başlat ]
Arkadaş Masası  code + [ Arkadaş Davet Et ], how many computers (1–3), who is there, [ Oyunu Başlat ]
Misafir         “Online oynamak için bir kez giriş yapmanız gerekir.” + the sign-in buttons and the terms, right here
```
* The phone of the person who opened the table is the referee. The others only ever receive what they may see.
* A messenger copies only whole messages. So the field takes the whole invitation (“Bir El Daha’da masama katıl! Kod: PANA7”) and keeps the
  code. Its button appears when the code is complete, above the keyboard; the key of the keyboard does the same.
* A table for friends that is closed takes its code with it. So the host who is still alone there is asked first (“Masa kapatılsın mı?
  Gönderdiğiniz kod artık çalışmaz.”), and the page cannot be pulled down by accident. Everybody else can come back with the same code.
* **Nobody who is doing something is hurried** (`TurnWatch`). The others must not wait for ever for a phone that lies on a table, but a
  slow player is not an absent one. So as long as she touches her cards, her phone asks the referee for more time by itself, twice 60 s,
  and she sees nothing of it. Whoever looks at the tray or at a panel is given longer between two touches. Only somebody who does
  nothing is reminded, with the signal of her turn and a number that is true: “30 saniye kaldı — Biraz daha zaman ver”. Any touch is
  the answer. The tray and the panels cover the banner; there the same sentence takes the place of the top row, and nothing else moves.
  A turn that ran out makes only the *beginning* of the next one short: with her first move it is a normal turn again. (Before, one slow
  turn made all the following ones 30 s long, and the banner said so instead of what to do.) When the computer has thrown a card for her,
  the banner says which one until her next turn.
* When somebody leaves or stays away, a computer plays their seat; nobody waits. The others are told who has left, once, while it
  is not their own turn ("Ayşe ayrıldı. Yerine bilgisayar oynuyor."). When the referee leaves, the table closes and
  everybody is told.
* **A closed app is not leaving.** Phones close apps in the background, for a call or for want of memory. The table is remembered on the
  phone (`TableMemory`; on the phone of the referee with the whole game), and Home shows the way back for as long as the table is open, at most
  half an hour. The same seat, the same cards; the person in turn gets the full time again when it was the referee who was gone. After
  half an hour the referee’s table is closed for everybody. It works in the lobby too: the code is sent with another app.
* **Strangers see nothing of her but her first name.** A Google account brings the full name along; the app cuts it, and never falls
  back to the email address. A name she typed herself stays as it is. There is no chat. `Bildir` stands next to every other person before the game and in
  `? Yardım` during it. It asks once and then does both: the report goes to us, and the person is blocked **on this phone only** — the
  name becomes “Oyuncu 2” at once, and random tables where they sit are left out. Settings can undo it. Nobody is told.
* Names with rude words are shown as “Oyuncu 2” without anybody having to do anything (`NameRules`).
* Signing in says which terms are accepted and links to them.

---

## 5. Preparing the hand (the core interaction)

### 5.1 Layout algorithm — `HandLayout`

```
W        = containerWidth − 16                       // 8 pt inside the rail
n        = the most cards she holds in this turn     // the drawn card takes a free place, no other card moves
cardW    = cardScale.width  (96 / 112 / 128)
minStep  = max(34, 0.36 × cardW)                     // 34 pt = the corner index block
maxPerRow = floor((W − cardW) / minStep) + 1
rows      = min(3, ceil(n / maxPerRow))
perRow    = ceil(n / rows)                           // rows are balanced, last row is the shortest
step      = min(0.86 × cardW, (W − cardW) / max(1, perRow − 1))   // the whole width is used: the wider, the better to tap
stepFloor = 0.32 × cardW                             // only reached at 3 rows + Çok Büyük
rowStepY  = 0.62 × cardH                             // lower rows cover the BOTTOM of the row above,
                                                     // so every corner index stays visible
handHeight = (rows − 1) × rowStepY + cardH + 24      // 24 = lift room for the selected card
             + 28 × letters + 16                      // header and rail; groups with captions: + 30 a row
```
Worked cases for 14 cards (a turn before she has opened), height without header and rail:
| Phone | Scale | rows × perRow | step | height |
|---|---|---|---|---|
| 393 pt, W 345 | Normal 96 | 2 × 7 | 41.5 | 242 |
| | Büyük 112 | 3 × 5 | 58.3 | 375 |
| | Çok Büyük 128 | 3 × 5 | 54.3 | 425 |
| 440 pt, W 392 | Normal 96 | 2 × 7 | 49.3 | 242 |
| tablet, W 672 | Normal 96 | 1 × 14 | 44.3 | 158 |

On phones the table is often drawn smaller than 1:1 (§4.4); the cards then overlap less, not more. `HandLayoutTest` (Android) checks
that every card stays inside, shows at least 34 pt and does not move when a card is drawn; both apps use the same numbers.

An arranged hand (§5.5) is packed group by group. Every row takes room from the table, so it gets as few rows as possible while at
least 0.46 of each card shows; only a hand that would need more than three rows goes down to 0.30. After that the cards move apart, up
to 0.86, as long as no further row is needed.

Rows are **filled left to right, top row first**, and the order is the player’s order — a drag that crosses
a row boundary is legal and lands where the indicator says.

### 5.2 Drag to reorder

* **No long press.** A `DragGesture(minimumDistance: 0)` on each card: movement < 12 pt on release = tap
  (select); movement ≥ 12 pt = reorder begins immediately. (Long-press is a documented problem for hands
  with tremor.)
* The dragged card follows the finger at 1.08× with a doubled shadow and 0.95 opacity.
* A **6 pt `accent` vertical bar with a downward triangle** marks the insertion gap; neighbouring cards
  slide apart by `step` to open a real gap. The drop target is the *gap*, hit region ±40 pt, and the
  nearest gap always wins — there is no “missed” drop.
* Dropping outside the hand rail springs the card home. **A drag can never lose, play or discard a card.**
* Reordering is local only (`order: [Int]`) and always pushes an entry on the arrangement undo stack.
* Auto-scroll is not needed: the hand never scrolls.
* Edge cases: (a) a second finger is ignored while a drag is live; (b) if the hand changes underneath a
  live drag (a claim by another player adds a card), the new card is appended and the drag continues;
  (c) if the card leaves the hand for real (the turn was undone), the drag cancels silently.

### 5.3 Tap alternatives (every drag has one)

1. Tap a card → it lifts, and the toolbar’s first two buttons become `← Sola taşı` / `Sağa taşı →`
   (56 pt, hold to repeat at 4/s). One position per tap.
2. Or tap a card, then tap a **gap** between two other cards → it moves there.
3. The same select-then-tap-destination model is used for melding (tap card → tap table group) and for the
   tray (tap card → tap plate). **One interaction model for the entire game.**

### 5.4 Sorting

`Sırala ⌄` opens a menu with two 60 pt rows:
* **Sayıya göre** — rank ascending, suits grouped within a rank (sets come together); jokers last.
* **Renge göre** — suit order ♠ ♥ ♣ ♦, rank ascending within a suit (runs come together); jokers last.

Sorting animates card by card (30 ms stagger) and pushes an undo entry. Sorting never happens by itself,
at any time, including after a draw — except once at the deal, which is the expected starting state.

### 5.5 “Otomatik Diz” — the flagship

One tap re-orders the hand into groups with **visible gaps** between them and a caption under each group:
```
[ 7♠ 7♥ 7♣ ]   [ 4♦ 5♦ 6♦ ]   [ 🂿 ]    [ K♠ 9♣ 3♥ ]
  üçlü küt       üçlü seri      joker     tek kartlar
```
* A group that is one card short of what the contract needs ends with a **dashed empty slot**, and its caption says
  `bir kart eksik` instead of the name of the group — she instantly knows what to look for in the discard pile.
* Gap between groups = `max(14, 0.24 × cardW)`; the caption is `label 18` on the rail. A group that goes on in the next row
  has its caption there too: the one above it belongs to other cards.
* It never changes which cards she holds, and it is always undoable.
* The room for one more card is kept while she waits, so the cards do not shrink when she draws.

**Algorithm** — `Solver.arrangeHand(hand:contract:config:) -> HandArrangement` (pure, deterministic,
unit-tested in `AmerikanoCore`):
1. Enumerate candidates: for every `(kind, size)` in `contract.expanded`, all complete groups from
   `candidates(kind:size:from:)`; then all complete sets/runs of size ≥ 3; then pairs; then
   two-card run fragments (same suit, adjacent ranks).
2. Score each candidate: `contractRelevant ? 1000 : 0` + `100 × cards.count` + `savedPenalty` +
   `complete ? 50 : 0`.
3. Greedily take the highest-scoring candidate that shares no card with an already-taken one, until no
   candidate scores > 0.
4. Jokers: attach each joker to the group it best completes (a partial group that becomes complete beats
   one that is already complete); otherwise its own single-card group placed just before the leftovers.
5. Leftovers: one final group, sorted by suit then rank, captioned `tek kartlar`.
6. Output `order` = concatenation of the groups in the order complete-contract-groups → other complete
   groups → partials → joker → leftovers.

### 5.6 Undo

Two stacks, both always visible as one **↶ Geri Al** button:
* **Arrangement stack** (view-local, `HandArrangeState`, depth 20): order changes, sorts, auto-arrange,
  tray edits, selection. Available in every mode, including online.
* **Turn stack** (`HostSession.history`, offline only, depth 40): `GameState` is a `Codable` value type,
  so a snapshot is pushed before every successful `apply`. `undo()` restores the state at the **start of
  the player’s current turn**, including any bot moves that have already run, and re-drives the bot loop.
  Available until another human-visible event (online: never — the button then explains
  “Oynanan hamleler geri alınamaz, ama kartlarınızın sırasını değiştirebilirsiniz.”).

`Geri Al` is never disabled. When there is nothing to undo, it says so in the coach banner.

### 5.7 Never move cards under her finger

* A drawn or claimed card is appended to the **end** of her order with a “yeni” badge for 3 s. Nothing else moves. The badges
  lie above the cards: when two come at once, the second would cut the word on the first.
* Cards in the tray keep their place in the hand with a “tepside” ribbon. They are never faded or removed.
* No implicit re-sort, ever.

---

## 6. Where things are

| What | iPhone / iPad | Android |
|---|---|---|
| Rules, computers, hints, tray, online policy | `Packages/AmerikanoCore` | `android/core` — a port; both must replay the recorded games in `Packages/AmerikanoCore/Golden` exactly |
| Colours, letters, sizes, buttons | `App/Views/Theme.swift`, `Components/ShellComponents.swift` | `ui/Theme.kt`, `ui/Shell.kt` |
| Cards, logo | `CardView.swift`, `MeldView.swift`, `LogoView.swift` | `ui/CardView.kt`, `ui/MeldView.kt`, `ui/Logo.kt` |
| The table | `GameView.swift`, `GameStage.swift`, `PlayerPlate.swift`, `HandView.swift`, `SmallCards.swift`, `MiniGroups.swift`, `OpeningTrayView.swift`, `TableMotion.swift` | `game/*` |
| Other screens | `App/Views/*` | `screens/*` |
| Referee, saved game | `App/Session` | `session/*` |
| Sign-in, tables on the server, the way back to a table, blocked people | `App/Services` | `online/*` |
| All texts | `App/Localization/L10n.swift` | `text/L10nTable.kt`, generated from it by `Tools/make_android_strings.py` |
| Sounds, icon | `App/Sounds`, `Assets.xcassets` | the same files, copied by the build |

Rules that keep it together:
* No player-facing text in the engine; errors of the engine are translated into a sentence for the coach banner.
* A change of a rule or of a computer’s decision changes the recorded games. Record them again
  (`UPDATE_GOLDEN=1 swift test --filter GoldenTests`) and port the change; the Kotlin tests fail until both agree.
* The other phones get a state without hidden cards and without the seed of the shuffle.

---

## 7. How the look is checked

* iPhone and iPad: the Debug build opens any screen by name (`App/Debug/ScreenshotMode.swift`); `layout-qa.yml` photographs the table
  and the online screens on an iPhone SE, a 390 pt iPhone (also with large letters), an iPhone Air and an iPad, in both languages.
  `UITests/PlaysThroughTests.swift` plays the app on an iPhone SE and an iPad by reading the screen and pressing what it can read: the
  lesson, the first turns, leaving, closing the app and continuing; on a larger iPhone a whole hand that follows every hint. It also
  types her name and a code on the iPhone SE: the button that goes with it may not be behind the keyboard.
* Android: `PicturesTest` draws every screen on a phone, a small phone, a phone with large letters and a tablet both ways, and fails
  when a text is cut off or a word is broken (one of the pictures holds every sentence of the coach banner, with long names in it); `PlaysThroughTest` plays whole games by touching the screen. `Tools/android_smoke.py` plays
  the finished app on real Android 7 and Android 16 systems: it follows the lesson, plays three turns, closes the app and continues.
* Online: `Tools/android_together.py` lets two Android phones play with each other, `Tools/ios_together.py` an iPhone with an Android
  phone. Their pictures show what a real table for two looks like: who sits there, the silent host, the way back, a blocked person.

---

## 8. Acceptance checks (every change)

1. Can a first-time 70-year-old finish a turn with no help? (çek → düzenle → aç → at)
2. Is there exactly one obviously-biggest thing to tap at every moment?
3. Is every control labelled with a **word** and ≥ 56 pt (≥ 48 pt on the glass at a table that is drawn smaller)?
4. Is `Geri Al` visible, and can every non-committing action be undone?
5. Is any text below 17 pt, or below 7 : 1 contrast, or drawn with `.opacity()`?
6. Does anything move, commit or expire without a tap?
7. Does the app ever say what she did wrong instead of preventing it?
8. Is any English or technical word visible in the Turkish UI (“grup”, “stage”, “meld”, “OK”)?
9. Does the layout survive large letters, Çok Büyük cards, 375 × 667 (iPhone SE) and 360 × 640 (small Android)?
10. Does VoiceOver read the hand, the melds and the coach banner?

---

## 9. Texts

All texts are in `App/Localization/L10n.swift`, Turkish and English side by side; Android gets the same table from
`Tools/make_android_strings.py`. `Tools/check_l10n.py` (CI) checks that both languages have the same keys and placeholders and that
no key is missing. New texts follow §1.2.

---

## 10. What was tried and removed

| Removed | Replaced by |
|---|---|
| `Öner` / `Grup` / `Aç` / `At` button row | coach banner + one-action stage + opening tray (§4.4) |
| `staged` gold text capsules, `dimmed` cards | real cards in tray plates, “tepside” ribbon (§4.4) |
| fading 2.5 s toast | persistent message in the coach banner |
| “Nereye işlensin?” verb dialog | two pictures (§4.4) |
| 1.8 s “Ortadan Al” that shifts the layout, later 8 s of waiting for every card | a question only when the card helps her, no clock offline (§4.4) |
| 75 s auto-play of a human turn | no offline timer; online a clock that waits for whoever is busy (§4.11) |
| `xmark.circle.fill` exit, `list.number` scoreboard | labelled `Çık` and `Puan Tablosu` buttons |
| horizontal scrolling hand | 2–3 row grid, everything visible (§5.1) |
| boxes with only a name and “13 kart” | plates that say what the player did last (§4.4) |
| a list of moves as text | cards that travel (§3.6) |
| choosing the plate before the card | the tray finds the plate (§4.4) |
| 16 hands as the only length | 4 / 8 / all, and “Bir El Daha” (§4.3) |
| `🤖` prefix | the word **Bilgisayar** |
| `🃏` emoji joker | drawn joker mark |
| `.preferredColorScheme(.dark)` felt-everywhere UI | warm light paper screens + green felt table only |
| `sen` forms throughout | `siz` forms throughout |
