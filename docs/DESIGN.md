# Bir El Daha — Design Specification (v1)

**Status:** decided. This document is the contract. Where it conflicts with existing code, this document wins.
**Owner:** Lead designer. **Implementers:** FOUNDATION, TABLE, SHELL, ENGINE (see §7).
**Inputs:** `docs/UX_AUDIT.md`, benchmarking report, `amerikano_kut_kurallar.md`, current source.
**Primary user:** emekli hanımlar, 60–80. Reading glasses, imprecise touch, no jargon, no time pressure.

> **The one rule:** at every moment the screen answers *“Şimdi ne yapmalıyım?”* in one short Turkish
> sentence she can read from 40 cm, and the thing she must tap is the biggest, brightest thing on screen.
> **The second rule:** nothing irreversible happens without a second, deliberate tap, and everything
> reversible has a visible **Geri Al**.

---

## 0. Decisions at a glance

| Question | Decision |
|---|---|
| Game name | **Bir El Daha** (App Store: `Bir El Daha: Amerikano Küt`) |
| Tagline (TR) | **“Bir el daha, bir çay daha.”** |
| Subtitle (EN) | **“Amerikano Küt card game”** |
| Logo | Three fanned cards; the front card carries a tulip that is also an ince belli çay bardağı |
| Theme | One warm **light** theme. `.preferredColorScheme(.light)`. Table stays deep green felt. |
| Dark mode | Not in v1. Tokens are structured so it can be added without touching call sites. |
| Currency / chips / betting | **Never.** Abstract points only (App Store 4+, no gambling descriptor). |
| Ads | **None in v1.** No ad SDK, no placeholder. |
| Default card size | Normal (96 pt). Büyük 112, Çok Büyük 128. |
| Four-colour deck | Default **ON** |
| Game speed | Default **Yavaş** |
| Language | Default = phone language, falls back to Turkish |
| Undo | Unlimited local arrangement undo; full turn undo offline |
| Autosave | Every state change, offline games. “Devam Et” on Home. |
| Timers | None offline. Online 180 s + “Biraz daha zaman ver”; timeout plays only the forced draw. |
| Orientation | iPhone portrait; iPad portrait + landscape |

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
| Home header | `LogoView(size: 72)` + wordmark 40 pt | 72 |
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
| `danger` | `#A31220` | Çık, Odadan ayrıl (text/border only, never a big red fill) | **7.9 : 1** on white |

**Table**
| Token | Hex | Use | Contrast |
|---|---|---|---|
| `felt` | `#2A6145` | table background | white on it **7.3 : 1** |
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
player = `accent` ring **and** a ▸ marker **and** the word “oynuyor”. Selected card = lifted 24 pt **and**
`accent` 4 pt border.

### 3.2 Typography

System font, `.rounded` design, Dynamic Type via `@ScaledMetric(relativeTo:)` clamped to ×1.35 so the
layout cannot break. Card sizes do **not** follow Dynamic Type — they follow the `cardScale` setting.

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
`0.50 × w`. At 96 pt this is a 34.6 pt rank — readable when 35 pt of the card is showing.

### 3.3 Spacing, radii, metrics

```
spacing : xs 4 · s 8 · m 12 · l 16 · xl 24 · xxl 32        gutter = 16
radius  : chip 14 · button 18 · panel 20 · tray 24 · card = 0.10 × cardWidth
shadow  : y 2, blur 6, black 12 %   (cards: y 3, blur 8, black 18 %)
```

| Metric | Value |
|---|---|
| `minTap` | 56 |
| `buttonPrimary` height | 68 |
| `buttonSecondary` height | 60 |
| `buttonQuiet` height | 56 |
| gap between adjacent targets | ≥ 12 |
| `coachBannerMin` | 88 |
| `pileCardWidth` | 104 |
| `meldCardWidth` | 64 (Büyük 72, Çok Büyük 80) |
| `trayCardWidth` | 84 |
| hand card width | 96 / 112 / 128 |

### 3.4 Button styles

| Style | Fill | Text | Height | Notes |
|---|---|---|---|---|
| `.primary` | `primary` | `onPrimary` 24 | 68 | full width, one per screen region |
| `.ready` | `accent` | `onAccent` 24 | 68 | only for “Açılışı göster” / “Masaya aç” |
| `.secondary` | `surface` | `primary` 22, 2.5 pt `primary` border | 60 | |
| `.quiet` | `canvasDeep` | `ink` 22 | 56 | toolbar buttons |
| `.onFelt` | `#FFFFFF` | `ink` 22 | 60 | buttons that sit on the felt |
| `.destructiveText` | clear | `danger` 22, 2 pt border | 56 | Çık, Odadan ayrıl |

Pressed: fill → `primaryPressed` or 92 % scale on `.quiet`. Disabled buttons are **never** shown; a button
that cannot be used is replaced by an explanatory line in the coach banner.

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
* Face-down: `cardBack` with a cream lattice of 3 diagonals each way; no logo (it muddies at 64 pt).
* The old `dimmed` opacity-0.45 treatment is removed everywhere. Cards never fade.

### 3.6 Motion and feedback

| Event | Motion | Sound | Haptic |
|---|---|---|---|
| Card drawn | flies pile → slot, 0.35 s × speed, lands with “yeni” badge 3 s | soft deal | `.light` |
| Sort / auto-arrange | staggered 30 ms per card, spring | soft shuffle | `.light` |
| Open (masaya aç) | cards fly to the table, 0.5 s | chime | `.success` |
| Lay off | card flies into the meld | tick | `.light` |
| Discard | card flies to the discard pile | tick | `.medium` |
| Undo | reverse of the last motion, 0.25 s | soft | `.light` |
| Illegal / nothing to undo | **no motion, no sound**, coach banner explains | — | — |

`Reduce Motion` → cross-fades, no flights, no pulsing. All durations multiplied by
`AppSettings.gameSpeed.animation`.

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
   [  Google ile devam et  ]           .secondary, 60 pt
   ──────────  ya da  ──────────
   [ Adınız                ]           text field, 60 pt, body 20
   [  Misafir olarak oyna  ]           .quiet, 60 pt
   Misafirken bilgisayara karşı oynayabilirsiniz.   body 20, inkSoft, centred
```
Background `canvas`. No felt here — this is a paper screen.

### 4.2 Home

```
┌─────────────────────────────────────────┐
│ (A) Ayla                     ⋯          │  profile row, 72 pt, surface panel
├─────────────────────────────────────────┤
│        [ LogoView 72 ]                   │
│        Bir El Daha                       │  display 40
│        Bir el daha, bir çay daha         │  body 20 inkSoft
│                                          │
│ ┌──────────────────────────────────────┐ │
│ │ ▸ Devam Et                           │ │  .ready, 76 pt — only if a save exists
│ │   3. el · Bir üçlü küt + bir üçlü seri│ │  label 18 under the title
│ └──────────────────────────────────────┘ │
│ [ Yeni Oyun ]                            │  .primary 68
│   Bilgisayara karşı                      │  label 18, inkSoft, under the button
│ [ Arkadaşlarla Oyna ]                    │  .secondary 60
│ [ Nasıl Oynanır ]                        │  .secondary 60
│ [ Ayarlar ]                              │  .quiet 56
│                                          │
│ Kartlar her elde rastgele dağıtılır.     │  body 20 inkSoft, centred, 2 lines
│ Bilgisayar sizin kartlarınızı görmez.    │
└─────────────────────────────────────────┘
```
* The fairness sentence is permanent on Home. It is the cheapest defence against the #2 one-star cause.
* `⋯` menu: “Adı değiştir”, “Çıkış yap”. Labelled, 56 pt rows.
* If a saved game exists, **Devam Et** is the top, gold, biggest button, and **Yeni Oyun** asks for
  confirmation (“Kayıtlı oyununuz silinecek. Yine de yeni oyun?”) — two-step, because it is destructive.

### 4.3 New game setup

One screen, two questions, both pre-answered.
```
Yeni Oyun                                  title 30

Kaç kişi oynayacak?                        headline 26
[  3  ] [  4 ✓ ] [  5  ]                   three 72 pt buttons, selected = accent fill

Bilgisayar ne kadar zorlu olsun?           headline 26
[ Kolay ] [ Orta ✓ ] [ Zor ]               three 72 pt buttons
Kolay: yeni başlayanlar için.              label 18 inkSoft, changes with the selection

[ Gelişmiş ayarlar          ⌄ ]            .quiet 56, collapsed by default
    El listesi      Kolay Set (16 el)      inside: 60 pt rows, plain wording
    El sırası       Sıralı / Karışık
    Ortadan alma    4 hak
    Açamama cezası  100 puan

[      Oyuna Başla      ]                  .primary 68, pinned to the bottom
```
Defaults: 4 players, Orta, Kolay Set 16, sıralı, current `RuleConfig()` values. First-ever game defaults to
**Kolay** and, after “Oyuna Başla”, launches the interactive tutorial if `hasSeenTutorial == false`.

### 4.4 Game table — the spine

Vertical space priority (highest first): **hand → coach banner → stage → hand toolbar → opponents → top bar
→ table**. The table region is the only flexible one; it collapses to a 44 pt summary strip when the
remainder falls below 90 pt. If the pinned stack still does not fit (Çok Büyük on a 667 pt screen), the
cascade is: shrink hand cards by up to 15 % → opponents strip to 48 pt compact → never scroll the screen.

```
┌──────────────────────────────────────────────────────┐
│ [Çık]   El 3 / 16                            [ ? ]   │ 44  top bar, onFelt
│         Bu el: 1 üçlü küt + 1 üçlü seri              │ 28  goal line, body 20
├──────────────────────────────────────────────────────┤
│  Ayşe          ▸ Mehmet         Zeynep               │ 64  opponents
│  9 kart · açtı   11 kart          8 kart             │     label 18 + body 20
├──────────────────────────────────────────────────────┤
│  MASA                                                │ flex ≥ 160 (scrolls inside)
│  Ayşe — üçlü küt        [7♠][7♥][7♣]                 │  meld cards 64 pt
│  Ayşe — üçlü seri       [4♦][5♦][6♦]                 │  group caption label 18
├──────────────────────────────────────────────────────┤
│ ★ SIRA SİZDE — Bir kart çekin.                       │ 88  COACH BANNER
│   ●Çek ──── ○Aç/İşle ──── ○At                        │     3-step progress, label 18
├──────────────────────────────────────────────────────┤
│                    STAGE (changes per step)          │ 76…190
├──────────────────────────────────────────────────────┤
│ [ Sırala ⌄ ] [ Otomatik Diz ] [ ↶ Geri Al ] [ İpucu ]│ 56  hand toolbar
│ ELİNİZ (13 kart)                                     │ 24
│  ┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐                    │ 220 hand, 2 rows
│    ┌──┐┌──┐┌──┐┌──┐┌──┐                              │
└──────────────────────────────────────────────────────┘
```

**Top bar.** `Çık` is a labelled `.destructiveText` button in the top-left, 16 pt from the edge, and its
confirmation says “Oyun kaydedilir, sonra devam edebilirsiniz.” `?` opens a 3-item sheet: “Bu elde ne
gerekiyor?”, “Nasıl oynanır?”, “Baştan anlat”. The room code (online) sits under the goal line, 18 pt.

**Opponents.** Name (label 18) + “%d kart” (body 20) + “açtı” when opened. Active opponent: `accent` ring,
▸ before the name, and “oynuyor” instead of the card count. Bots show the word **Bilgisayar** under the
name — never an emoji. Tapping an opponent does nothing (no accidental state).

**Table melds.** Grouped by owner, owner line = “Sizin gruplarınız” / “Ayşe’nin grupları” (label 18, onFelt).
Each meld is a plate: `feltDeep` background, radius 16, cards at `meldCardWidth`, overlap ≤ 42 %, and a
caption under it in plain Turkish (“üçlü küt”, “dörtlü seri”). When a hand card is selected, every meld that
accepts it gets a `success` 4 pt border and a “+” badge; the others are unchanged (never dimmed).
Collapsed state (during Çek on a small screen): one row, `“Masada 4 grup var — görmek için dokunun”`.

**Coach banner.** The single most important element. `accent` fill when it is her turn, `surface` when it is
not. `onAccent` / `ink` text at headline 26 semibold, max 2 lines. Under it the three-step progress:
`Çek → Aç/İşle → At`, current step filled, done steps ticked. When the banner is actionable (opening ready)
the whole banner is the button and gains a chevron. It is an accessibility live region.

Banner copy by state — see the `coach.*` keys in §9.3.

**Stage** (the only place with actionable controls, max 3):

| Step | Stage content | Height |
|---|---|---|
| Çek (my turn) | two 104 pt cards side by side, each with a full-width button under it: `Desteden çek` (shows the remaining count) and `Yerden al (7♥)`. Plus a **permanently reserved** third row for `Ortadan al (7♥) · +1 kart çekersiniz` with a countdown ring | 190 |
| Çek (not my turn) | the same two cards, not tappable, plus “Ayşe oynuyor…” — layout never shifts | 190 |
| Aç (can open) | `.ready` button `Açılışı göster` (full width) + `.quiet` `Kendim dizeyim` | 76 |
| Aç (cannot yet) | nothing; the banner explains what is missing | 0 |
| İşle / At | `.primary` `7♥ kartını at` (appears only when exactly one card is selected) + `.quiet` `Vazgeç` | 76 |
| El sonu | result panel (below) covers the screen | — |

**Discard is two taps, always.** Tap the card (it lifts) → the stage button names it → tap the button.

**Opening tray** (`OpeningTrayView`) slides up over the table region, never over the hand:
```
Açılış Tepsisi                                  headline 26
Bu el için gereken:                             body 20
  ✓ üçlü küt        7♠ 7♥ 7♣
  ✗ üçlü seri       bir kart eksik              warning colour + words
┌ 1. grup ────────────┐ ┌ 2. grup ────────────┐
│ [7♠][7♥][7♣]        │ │ [4♦][5♦] [ + ]      │  trayCardWidth 84
│ üçlü küt — tamam ✓  │ │ bir kart daha lazım │
└─────────────────────┘ └─────────────────────┘
[ Yeni grup ]  [ Yardım et ]
[         Masaya aç          ]                  .ready 68 — shown even when not yet
Sıralı üçlü eksik                               possible, with the reason under it
[ Kapat ]
```
Guided path (default, 2 taps): banner “Açılışınız hazır! Göstereyim mi?” → tray pre-filled by
`Advisor.hint` → “Masaya aç”. **Never auto-commit.** Manual path: tap a card in the hand → it flies into
the current plate; “Yeni grup” starts the next; tapping a card in a plate returns it to the hand. Plates
validate live via `Meld.make` and say, in words, `tamam` / `bir kart daha lazım` / `bu kartlar birlikte
olmaz — aynı işaretten sıralı olmalı`. Cards used in a plate stay visible in the hand with a “tepside”
ribbon.

Arabitiş (`contract.goOutFromHand`): checklist becomes “Tüm kartlarınız gruplara girmeli, en fazla 1 kart
atabilirsiniz.”, the leftover sits in a labelled `atılacak kart` slot, and the button reads `Elimi bitir`.

**Lay-off.** Select a card → legal melds light up → tap the meld. One option ⇒ done, no dialog. Two options
⇒ a sheet showing **two pictures** of the resulting group (card at the front vs. at the back) with the
caption “Başa eklensin” / “Sona eklensin” under each picture — pictures first, words second. Joker swap is
always announced in the banner: “Jokeri aldınız. Bu jokeri bu turda kullanamazsınız.”

### 4.5 Hand area

See §5 for the interaction spec. Visual: `feltDeep` rail, rounded 20, 8 pt inset. Header line “ELİNİZ
(13 kart)” label 18 onFelt. Toolbar above the header (so it is far from the cards and cannot be mis-hit):
`Sırala ⌄` (menu: Sayıya göre / Renge göre), `Otomatik Diz`, `↶ Geri Al`, `İpucu` — four `.quiet` buttons,
56 pt, each with a word; icons are decorative. On 375 pt screens the toolbar wraps to two rows of two.

### 4.6 Result (end of hand)

Full-screen panel over the table, `surface`, radius 24, 24 pt margins. **No auto-advance, ever.**
```
El bitti                                   title 30
Ayşe eli bitirdi                           headline 26
Jokerle bitti — puanlar iki katı           body 20, accent chip

Siz          42 puan      + 100 açamadı    number 22 per row, 60 pt rows
Ayşe          0 puan
Mehmet       18 puan
Zeynep       31 puan

[      Sonraki El      ]                   .primary 68
[    Puan Tablosu      ]                   .secondary 60
```
Online non-host: the primary button is replaced by the sentence “Ev sahibinin devam etmesi bekleniyor…”.
Game over: 🏆 + “Kazanan: Ayşe” + “En düşük puan kazanır”, then `Yeniden Oyna` and `Ana Sayfa`.

### 4.7 Scoreboard

```
Puan Tablosu                               title 30
En düşük puan kazanır                      body 20 inkSoft

        Siz   Ayşe  Mehmet  Zeynep         header row, label 18
1. el    12     0     34      22           60 pt rows, number 22
2. el   100    18      0      45           tap a row → detail sheet
─────────────────────────────
Toplam  112    18     34      67           bold, accent background row
```
Detail sheet for a hand: contract name in plain words, who finished, the multiplier **in words** (“Jokerle
bitti — puanlar iki katı”), each player’s remaining cards as real card pictures, and the +100 penalty
shown as its own line. This is the feature the standalone scoreboard apps exist for; it must be perfect.

### 4.8 Settings

Paper screen, 60 pt rows, every control labelled with words.
```
Ayarlar

Kart boyutu                     [ Normal ✓ ] [ Büyük ] [ Çok Büyük ]
   ┌──┐ live sample card at the chosen size, updates instantly

Dört renkli deste               [ Açık ✓ ]     toggle 60 pt
   ♠ siyah  ♥ kırmızı  ♣ yeşil  ♦ mavi         live sample row

Oyun hızı                       [ Yavaş ✓ ] [ Normal ] [ Hızlı ]
   Yavaş: bilgisayar düşünürken acele etmez.

Dil                             [ Telefon dili ✓ ] [ Türkçe ] [ English ]
Sesler                          [ Açık ✓ ]
Titreşim                        [ Açık ✓ ]

[ Oyunu baştan anlat ]          .secondary 60  → tutorial
[ Kurallar ]                    .secondary 60  → rules
Kartlar her elde rastgele dağıtılır. Bilgisayar sizin kartlarınızı görmez.
Sürüm 1.0
```

### 4.9 Interactive tutorial

A real game on a scripted deal (`Tutorial.scriptedState`), 7 steps, one concept each. Dimmed backdrop with
a spotlight cut-out around the element in question, a `surface` bubble with **one sentence** (body 20) and
two buttons: `Devam` (.primary 68) and `Geç` (.quiet 56). Every step waits for the real gesture; the
tutorial never plays for her.

| # | Spotlight | Copy (TR) |
|---|---|---|
| 1 | hand | “Bunlar sizin kartlarınız. İstediğiniz zaman parmağınızla sürükleyip yerlerini değiştirebilirsiniz.” |
| 2 | goal line | “Her elin bir hedefi var. Bu elde bir üçlü küt ve bir üçlü seri gerekiyor.” |
| 3 | deck + discard | “Sıra sizde. Önce bir kart çekin: kapalı desteden ya da yerdeki karttan.” |
| 4 | Otomatik Diz | “Kartlarınızı tek dokunuşla düzenleyebilirim. Deneyin.” |
| 5 | coach banner | “Açılışınız hazır olduğunda burası sararır ve size söyler.” |
| 6 | tray | “Grupları burada görüyorsunuz. ‘Masaya aç’ deyince kartlar masaya gider.” |
| 7 | hand + stage | “Son olarak bir kart atın, sıra diğer oyuncuya geçsin. Hepsi bu kadar!” |

Skippable at every step; re-openable from Settings and from the in-game `?`. On finish set
`hasSeenTutorial = true` and offer “Gerçek oyuna başla”.

### 4.10 Rules reference

Scrollable paper screen, sections as cards with **real card pictures**, body 20 throughout, no `List` of
raw sentences:
1. Oyunun amacı (2 sentences + the “en düşük puan kazanır” line)
2. Küt nedir? (picture: 7♠ 7♥ 7♣)
3. Seri nedir? (picture: 4♦ 5♦ 6♦)
4. Çift nedir?
5. Bir tur nasıl geçer? (Çek → Aç/İşle → At diagram, the same three chips as the coach banner)
6. Açmak (ilk turda açılamaz; ilk açılışta joker yok)
7. İşlemek (açtıktan 1 tur sonra)
8. Ortadan almak (+1 kart, el başına en fazla 4)
9. Joker (25 puan; masadaki jokeri gerçek kartla değiştirebilirsiniz)
10. Puanlar (As 11, J/Q/K 10, joker 25, açamayan +100, jokerle bitişte iki katı)
11. El listesi (the chosen rule set’s hands, numbered, plain names)

---

## 5. Preparing the hand (the core interaction)

### 5.1 Layout algorithm — `HandLayout`

```
W        = containerWidth − 32                       // 16 pt gutters
cardW    = cardScale.width  (96 / 112 / 128)
minStep  = max(34, 0.36 × cardW)                     // 34 pt = the corner index block
maxPerRow = floor((W − cardW) / minStep) + 1
rows      = min(3, ceil(n / maxPerRow))
perRow    = ceil(n / rows)                           // rows are balanced, last row is the shortest
step      = min(0.62 × cardW, (W − cardW) / max(1, perRow − 1))
stepFloor = 0.32 × cardW                             // only reached at 3 rows + Çok Büyük
rowStepY  = 0.62 × cardH                             // lower rows cover the BOTTOM of the row above,
                                                     // so every corner index stays visible
handHeight = (rows − 1) × rowStepY + cardH + 24      // 24 = lift room for the selected card
```
Worked cases at W = 361:
| Scale | cards | rows × perRow | step | height |
|---|---|---|---|---|
| Normal 96 | 16 | 2 × 8 | 37.9 | 220 |
| Büyük 112 | 16 | 3 × 6 | 49.8 | 356 |
| Çok Büyük 128 | 16 | 3 × 6 | 46.6 | 408 |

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
* A group that is one card short of what the contract needs shows a **dashed empty slot** captioned
  `bir kart eksik` — she instantly knows what to look for in the discard pile.
* Gap between groups = `1.6 × step`; the caption is `label 18` on the rail.
* It never changes which cards she holds, and it is always undoable.
* It is offered again as a chip inside the coach banner after every draw.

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

* A drawn or claimed card is appended to the **end** of her order with a “yeni” badge for 3 s. Nothing else
  moves.
* Cards in the tray keep their place in the hand with a “tepside” ribbon. They are never faded or removed.
* No implicit re-sort, ever.

---

## 6. Shared contract

Everything in this section is **frozen API**. Names and signatures are exactly as written. If you need a
change, the change is made here first.

### 6.1 `AppSettings` — `App/Settings/AppSettings.swift` (FOUNDATION)

```swift
import SwiftUI

public enum CardScale: String, CaseIterable, Codable {
    case normal, large, extraLarge
    var handWidth: CGFloat   { switch self { case .normal: 96; case .large: 112; case .extraLarge: 128 } }
    var meldWidth: CGFloat   { switch self { case .normal: 64; case .large: 72;  case .extraLarge: 80 } }
    var pileWidth: CGFloat   { switch self { case .normal: 104; case .large: 116; case .extraLarge: 128 } }
    var trayWidth: CGFloat   { switch self { case .normal: 84; case .large: 96;  case .extraLarge: 108 } }
    var titleKey: String     { "settings.card" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public enum GameSpeed: String, CaseIterable, Codable {
    case slow, normal, fast
    var botDelay: ClosedRange<Double> {
        switch self { case .slow: 1.6...2.4; case .normal: 1.0...1.5; case .fast: 0.4...0.7 }
    }
    var animation: Double  { switch self { case .slow: 1.35; case .normal: 1.0; case .fast: 0.7 } }
    var claimWindow: Double { switch self { case .slow: 8; case .normal: 6; case .fast: 4 } }
}

public enum AppLanguage: String, CaseIterable, Codable { case system, tr, en }

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var cardScale: CardScale      { didSet { save() } }   // default .normal
    @Published var fourColorDeck: Bool       { didSet { save() } }   // default true
    @Published var gameSpeed: GameSpeed      { didSet { save() } }   // default .slow
    @Published var language: AppLanguage     { didSet { save() } }   // default .system
    @Published var soundOn: Bool             { didSet { save() } }   // default true
    @Published var hapticsOn: Bool           { didSet { save() } }   // default true
    @Published var hasSeenTutorial: Bool     { didSet { save() } }   // default false

    var resolvedLanguage: AppLanguage        // .system → tr if the phone is Turkish, else .en
    var locale: Locale                       // for Text(_:) date/number formatting
}
```
Storage: one JSON blob under `UserDefaults.standard` key `"settings.v1"`. Every screen declares
`@EnvironmentObject var settings: AppSettings` so a language or card-size change re-renders it.

### 6.2 `Theme` — `App/Views/Theme.swift` (FOUNDATION)

`Theme.swift` must not import `AmerikanoCore` (the icon generator compiles it on macOS).

```swift
enum Theme {
    // Colours — §3.1, every token from that table, e.g.
    static let canvas, canvasDeep, surface, ink, inkSoft, line: Color
    static let primary, primaryPressed, onPrimary, accent, onAccent: Color
    static let success, warning, danger: Color
    static let felt, feltDeep, feltEdge, onFelt: Color
    static let cardFace, cardInk, cardBack, cardEdge: Color
    static func suitColor(_ suitRawValue: Int?, fourColor: Bool) -> Color   // Suit.rawValue, nil = joker
    static let feltGradient: LinearGradient

    // Type — §3.2
    static func display(_ s: CGFloat = 40) -> Font
    static let title, headline, body, bodyStrong, button, buttonLarge, label, number, small: Font

    // Metrics — §3.3
    enum M { static let xs, s, m, l, xl, xxl, gutter: CGFloat
             static let minTap, buttonPrimary, buttonSecondary, buttonQuiet: CGFloat
             static let coachBanner, radiusChip, radiusButton, radiusPanel, radiusTray: CGFloat }

    static func anim(_ base: Double = 0.3) -> Animation   // multiplied by gameSpeed.animation,
                                                          // returns .linear(0) under Reduce Motion
}

struct PrimaryButtonStyle: ButtonStyle { init(tint: Color = Theme.primary, text: Color = Theme.onPrimary) }
struct ReadyButtonStyle: ButtonStyle {}
struct SecondaryButtonStyle: ButtonStyle {}
struct QuietButtonStyle: ButtonStyle {}
struct OnFeltButtonStyle: ButtonStyle {}
struct DestructiveTextButtonStyle: ButtonStyle {}
struct PanelBackground: ViewModifier {}          // surface + radiusPanel + shadow
struct FlowLayout: Layout { var spacing: CGFloat = 8 }   // unchanged, moved here
```
`App/Views/Components/Feedback.swift` (FOUNDATION) holds everything UIKit-only, so `Theme.swift` stays
compilable on macOS for the icon generator:
```swift
enum Feedback { static func tap(); static func success(); static func deal(); static func discard() }
var reduceMotion: Bool      // UIAccessibility.isReduceMotionEnabled
```
Any iOS-only API inside `Theme.swift` (there should be none) must be wrapped in `#if canImport(UIKit)`.

### 6.3 `L10n` — `App/Localization/L10n.swift` (FOUNDATION)

```swift
func L(_ key: String) -> String
func L(_ key: String, _ args: CVarArg...) -> String        // String(format:) with positional specifiers

enum L10n {
    static func string(_ key: String) -> String
    static func contractPhrase(_ contract: Contract) -> String   // "1 üçlü küt + 1 üçlü seri"
    static func groupName(kind: GroupKind, size: Int) -> String  // "üçlü küt" / "dörtlü seri" / "çift"
    static func cardName(_ card: Card) -> String                 // VoiceOver: "Maça yedi", "Joker"
    static func possessive(_ name: String) -> String             // TR vowel harmony: Ayşe→Ayşe’nin,
                                                                 // Mehmet→Mehmet’in, Kemal→Kemal’in;
                                                                 // returns name unchanged when language == .en
    static let tr: [String: String]
    static let en: [String: String]
}
```
* A missing key returns `"⚠️" + key` in DEBUG and `key` in release. Builders who need a new key **do not
  edit `L10n.swift`** — they request it from the integrator, who adds it to the table in §9.
* `Contract.name` (a Turkish literal in the engine) is used only as a fallback; the UI always renders
  `L10n.contractPhrase(contract)`.

### 6.4 `LogoView` — `App/Views/LogoView.swift` (FOUNDATION)

```swift
struct LogoView: View {
    enum Style { case full, mono(ink: Color, paper: Color) }
    init(size: CGFloat, style: Style = .full)
}
struct Wordmark: View { init(size: CGFloat, showSubtitle: Bool = true) }   // logo + "Bir El Daha"
struct AppIconView: View { init(size: CGFloat = 1024) }                    // full-bleed, for the generator
```
Self-contained: no `AmerikanoCore`, no `L10n`, only SwiftUI + `Theme`.

### 6.5 `CardView` — `App/Views/CardView.swift` (TABLE)

```swift
struct CardView: View {
    init(_ card: Card,
         width: CGFloat,
         faceDown: Bool = false,
         selected: Bool = false,
         inTray: Bool = false,
         isNew: Bool = false,
         legalTarget: Bool = false,
         fourColor: Bool? = nil)     // nil = read AppSettings.shared.fourColorDeck
}
struct MeldView: View {
    init(_ meld: Meld, width: CGFloat, highlighted: Bool = false, showCaption: Bool = true)
}
struct CardSlotView: View { init(width: CGFloat, caption: String?) }   // dashed empty slot
```
`dimmed` is **removed** from the API. Accessibility: `.accessibilityLabel(L10n.cardName(card))`,
`.accessibilityValue(selected ? L("a11y.selected") : "")`,
`.accessibilityHint(L("a11y.cardHint"))`.

### 6.6 Engine additions — `Packages/AmerikanoCore` (ENGINE)

```swift
// Advisor.swift — language-neutral, no user-facing strings anywhere
public enum HintKind: String, Codable, Sendable {
    case drawDeck, drawDiscard, claim, openNow, layOff, discard, wait, cannotOpenYet, needCards, none
}
public struct MissingPiece: Codable, Hashable, Sendable {
    public var kind: GroupKind
    public var size: Int
    public var have: Int          // how many cards of that group she already holds
}
public struct Hint: Codable, Sendable {
    public var kind: HintKind
    public var cardIDs: [Int]                 // cards involved in the advice
    public var groups: [[Int]]                // suggested opening groups (kind == .openNow)
    public var meldID: Int?                   // lay-off target
    public var option: LayOffOption?
    public var discardID: Int?
    public var missing: [MissingPiece]        // kind == .needCards
    public var action: Action?                // the exact committable action, or nil
}
public struct ContractItem: Codable, Hashable, Sendable {
    public var kind: GroupKind
    public var size: Int
    public var satisfied: Bool
    public var have: Int
    public var cardIDs: [Int]
}
public enum Advisor {
    public static func hint(state: GameState, seat: Int) -> Hint
    public static func contractProgress(state: GameState, seat: Int) -> [ContractItem]
    public static func legalTargets(state: GameState, seat: Int, card: Int) -> [(meld: Int, options: [LayOffOption])]
    public static func canOpenNow(state: GameState, seat: Int) -> [[Int]]?      // nil = not yet
}

// Solver.swift additions
public struct HandGroup: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var kind: GroupKind?      // nil = leftovers
    public var cardIDs: [Int]
    public var complete: Bool
    public var missing: Int          // 0 when complete
    public var contractRelevant: Bool
}
public struct HandArrangement: Codable, Sendable {
    public var groups: [HandGroup]
    public var order: [Int]          // flattened card ids, gaps are implied by the groups
}
public extension Solver {
    static func arrangeHand(hand: [Card], contract: Contract, config: RuleConfig) -> HandArrangement
    static func sortedByRank(_ hand: [Card]) -> [Int]
    static func sortedBySuit(_ hand: [Card]) -> [Int]
}

// Tutorial.swift
public enum Tutorial {
    /// Deterministic 4-player deal: seat 0 holds 7♠ 7♥ 7♣ + 5♦ 6♦ and a useless rest; the discard top on
    /// her second turn is 4♦, so the scripted path is draw → Otomatik Diz → open → discard.
    public static func scriptedState(playerName: String, botNames: [String]) -> GameState
}

// GameState additions
public struct SeededRNG: RandomNumberGenerator, Sendable { public init(seed: UInt64) }
public extension GameState {
    init(players: [PlayerState], config: RuleConfig, seed: UInt64)     // provably reproducible deals
    static func scripted(players: [PlayerState], config: RuleConfig,
                         hands: [[Card]], deck: [Card], discard: [Card],
                         contractIndex: Int) -> GameState
}
```
`GameError` messages stay in the engine but are **never shown**: the UI maps `GameError` → a coach-banner
key. Prevention is the rule; a thrown error is a bug in the UI.

### 6.7 Session — `App/Session/GameSession.swift`, `App/Session/GameStore.swift` (ENGINE)

```swift
@MainActor class GameSession: ObservableObject, Identifiable {
    @Published var state: GameState?
    @Published var banner: BannerMessage?        // replaces `toast`; persistent, not a fading capsule
    @Published private(set) var canUndo: Bool
    var mySeat: Int
    var isHost: Bool
    var isOnline: Bool
    var roomCode: String?
    func submit(_ action: Action)
    func undo()
    func close()
}
struct BannerMessage: Equatable { var key: String; var args: [String]; var tone: Tone
                                  enum Tone { case info, ready, warning } }

@MainActor final class HostSession: GameSession {
    // history: [Snapshot] where Snapshot = (state: GameState, seat: Int, seq: Int); push before apply,
    // cap 40. undo() restores the state at the start of my current turn and re-drives the bot loop.
    // changed() → GameStore.shared.save(...) when !isOnline.
    // Bot delay = AppSettings.shared.gameSpeed.botDelay, claim window = .claimWindow (default 8 s).
    // Offline: NO turn timer. Online: 180 s, warning at 30 s, "Biraz daha zaman ver" adds 60 s (max ×2),
    // on timeout the host applies ONLY the forced draw — never a discard, never an open.
}

@MainActor final class GameStore {
    static let shared: GameStore
    var hasSavedGame: Bool
    var savedSummary: SavedSummary?
    func save(state: GameState, mySeat: Int, order: [Int])
    func resume() -> GameSession?
    func clear()
}
struct SavedSummary: Codable { var handIndex: Int; var handCount: Int; var contractKey: String
                               var playerNames: [String]; var savedAt: Date }
```
Autosave writes to `Application Support/current-game.json` (atomic, debounced 0.3 s). Only offline games
are saved.

---

## 7. File ownership

No file has two owners. Anything not listed is frozen for v1 (`App/Services/*`, `Backend`, `AuthService`,
`RoomService`).

### FOUNDATION
| File | Action |
|---|---|
| `App/Views/Theme.swift` | rewrite per §3 / §6.2; **remove** `CardView` and `MeldView` from it (TABLE recreates them in new files); keep `FlowLayout` and `PrimaryButtonStyle` (same name, new look) |
| `App/Settings/AppSettings.swift` | new, §6.1 |
| `App/Localization/L10n.swift` | new, §6.3 + **every key in §9** |
| `App/Views/LogoView.swift` | new, §2 / §6.4 |
| `App/Views/Components/Feedback.swift` | new, haptics + sound + `reduceMotion` (all UIKit-only code) |
| `Tools/make_icon.swift` | new, renders `AppIconView` at 1024 via `ImageRenderer` |
| `App/Resources/Assets.xcassets/AppIcon.appiconset/` | new, single 1024 universal icon |
| `project.yml` | display name `Bir El Daha`, asset catalog source + `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon` |

Icon pipeline (single source of truth — `LogoView.swift` and `Theme.swift` must compile on macOS):
```
swiftc -O -target arm64-apple-macos13 App/Views/LogoView.swift App/Views/Theme.swift \
       Tools/make_icon.swift -o /tmp/icongen && /tmp/icongen
```

### TABLE
`App/Views/GameView.swift` (rewrite), `App/Views/HandView.swift`, `App/Views/CoachBanner.swift`,
`App/Views/OpeningTrayView.swift`, `App/Views/CardView.swift`, `App/Views/MeldView.swift`,
`App/Views/ScoreboardView.swift`, `App/Views/ResultView.swift`.
Owns §4.4–§4.7 and all of §5’s view side. Consumes `Advisor`, `Solver.arrangeHand`, `session.undo()`.

### SHELL
`App/AmerikanoApp.swift` (inject `AppSettings`, `.preferredColorScheme(.light)`, `.environment(\.locale,)`),
`App/Views/LoginView.swift`, `App/Views/HomeView.swift`, `App/Views/NewGameView.swift`,
`App/Views/OnlineViews.swift`, `App/Views/SettingsView.swift`, `App/Views/TutorialView.swift`,
`App/Views/RulesView.swift`. Owns §4.1–§4.3, §4.8–§4.10. `BotSetupView`, `RuleOptionsSection` and the old
`RulesView` move out of `HomeView.swift` into their new homes.

### ENGINE
`Packages/AmerikanoCore/Sources/AmerikanoCore/*` (`Advisor.swift`, `Tutorial.swift`, additions to
`Solver.swift`, `GameState.swift`), `Packages/AmerikanoCore/Tests/*`, `App/Session/GameSession.swift`,
`App/Session/GameStore.swift`. Owns §6.6, §6.7.

### Integration order
1. FOUNDATION lands first (everything else compiles against it).
2. ENGINE lands second (`swift test` must pass; no UI dependency).
3. TABLE and SHELL land in parallel; the integrator runs `xcodebuild` — **nobody else runs it**.

---

## 8. Acceptance checks (every PR)

1. Can a first-time 70-year-old finish a turn with no help? (çek → düzenle → aç → at)
2. Is there exactly one obviously-biggest thing to tap at every moment?
3. Is every control ≥ 56 pt and labelled with a **word**?
4. Is `Geri Al` visible, and can every non-committing action be undone?
5. Is any text below 18 pt, or below 7 : 1 contrast, or drawn with `.opacity()`?
6. Does anything move, commit or expire without a tap?
7. Does the app ever say what she did wrong instead of preventing it?
8. Is any English or technical word visible in the Turkish UI (“grup”, “stage”, “meld”, “OK”)?
9. Does the layout survive Dynamic Type XXL, Çok Büyük cards and a 375 × 667 screen?
10. Does VoiceOver read the hand, the melds and the coach banner?

---

## 9. Localization keys

Every key below goes in `L10n.swift`. Format specifiers are positional (`%1$@`) wherever there is more
than one argument.

### 9.1 Common / accessibility

| Key | Türkçe | English |
|---|---|---|
| `common.ok` | Tamam | OK |
| `common.cancel` | Vazgeç | Cancel |
| `common.close` | Kapat | Close |
| `common.back` | Geri | Back |
| `common.next` | Devam | Next |
| `common.skip` | Geç | Skip |
| `common.yes` | Evet | Yes |
| `common.no` | Hayır | No |
| `common.undo` | Geri Al | Undo |
| `common.you` | Siz | You |
| `common.computer` | Bilgisayar | Computer |
| `common.points` | %d puan | %d points |
| `common.cards` | %d kart | %d cards |
| `common.loading` | Bağlanıyor… | Connecting… |
| `group.set` | %d’li küt | set of %d |
| `group.run` | %d’li seri | run of %d |
| `group.pair` | çift | pair |
| `group.joker` | joker | joker |
| `group.loose` | tek kartlar | odd cards |
| `group.missingOne` | bir kart eksik | one card missing |
| `suit.spades` | maça | spades |
| `suit.hearts` | kupa | hearts |
| `suit.clubs` | sinek | clubs |
| `suit.diamonds` | karo | diamonds |
| `rank.ace` | as | ace |
| `rank.jack` | vale | jack |
| `rank.queen` | kız | queen |
| `rank.king` | papaz | king |
| `a11y.card` | %1$@ %2$@ | %2$@ of %1$@ |
| `a11y.joker` | Joker | Joker |
| `a11y.faceDown` | Kapalı kart | Face-down card |
| `a11y.selected` | seçili | selected |
| `a11y.cardHint` | Seçmek için dokunun, taşımak için sürükleyin | Tap to select, drag to move |
| `a11y.hand` | Eliniz, %d kart | Your hand, %d cards |
| `a11y.meld` | %1$@: %2$@ | %1$@: %2$@ |
| `a11y.meldHint` | Buraya kart ekleyebilirsiniz | You can add a card here |

### 9.2 Login / Home / New game / Settings / Tutorial / Rules / Online (SHELL screens)

| Key | Türkçe | English |
|---|---|---|
| `app.name` | Bir El Daha | Bir El Daha |
| `app.subtitle` | Amerikano · Küt | Amerikano · Küt |
| `app.tagline` | Bir el daha, bir çay daha | One more hand, one more tea |
| `login.apple` | Apple ile devam et | Continue with Apple |
| `login.google` | Google ile devam et | Continue with Google |
| `login.or` | ya da | or |
| `login.namePlaceholder` | Adınız | Your name |
| `login.guest` | Misafir olarak oyna | Play as guest |
| `login.guestNote` | Misafirken bilgisayara karşı oynayabilirsiniz. | As a guest you can play against the computer. |
| `login.errorTitle` | Giriş yapılamadı | Could not sign in |
| `home.continue` | Devam Et | Continue |
| `home.continueDetail` | %1$d. el · %2$@ | Hand %1$d · %2$@ |
| `home.newGame` | Yeni Oyun | New Game |
| `home.newGameDetail` | Bilgisayara karşı | Against the computer |
| `home.online` | Arkadaşlarla Oyna | Play with Friends |
| `home.howTo` | Nasıl Oynanır | How to Play |
| `home.settings` | Ayarlar | Settings |
| `home.fairness` | Kartlar her elde rastgele dağıtılır. Bilgisayar sizin kartlarınızı görmez. | Cards are dealt at random every hand. The computer cannot see your cards. |
| `home.rename` | Adı değiştir | Change name |
| `home.signOut` | Çıkış yap | Sign out |
| `home.discardSaveTitle` | Kayıtlı oyununuz silinecek | Your saved game will be deleted |
| `home.discardSaveBody` | Yine de yeni bir oyun başlatalım mı? | Start a new game anyway? |
| `newgame.title` | Yeni Oyun | New Game |
| `newgame.players` | Kaç kişi oynayacak? | How many players? |
| `newgame.playerCount` | %d kişi | %d players |
| `newgame.level` | Bilgisayar ne kadar zorlu olsun? | How strong should the computer be? |
| `newgame.levelEasy` | Kolay | Easy |
| `newgame.levelNormal` | Orta | Medium |
| `newgame.levelHard` | Zor | Hard |
| `newgame.levelEasyHint` | Yeni başlayanlar için. | For new players. |
| `newgame.levelNormalHint` | Çoğu oyuncu için uygun. | Right for most players. |
| `newgame.levelHardHint` | Deneyimli oyuncular için. | For experienced players. |
| `newgame.advanced` | Gelişmiş ayarlar | Advanced settings |
| `newgame.handList` | El listesi | Hand list |
| `newgame.handOrder` | El sırası | Hand order |
| `newgame.orderSequential` | Sıralı | In order |
| `newgame.orderRandom` | Karışık | Shuffled |
| `newgame.claimLimit` | Ortadan alma hakkı | Out-of-turn picks |
| `newgame.claimExtra` | Ortadan alınca bir kart daha çek | Draw an extra card when you pick |
| `newgame.notOpenedPenalty` | Açamama cezası | Penalty for not opening |
| `newgame.start` | Oyuna Başla | Start Game |
| `settings.title` | Ayarlar | Settings |
| `settings.cardSize` | Kart boyutu | Card size |
| `settings.cardNormal` | Normal | Normal |
| `settings.cardLarge` | Büyük | Large |
| `settings.cardExtraLarge` | Çok Büyük | Extra Large |
| `settings.fourColor` | Dört renkli deste | Four-colour deck |
| `settings.fourColorDetail` | Maça siyah, kupa kırmızı, sinek yeşil, karo mavi. | Spades black, hearts red, clubs green, diamonds blue. |
| `settings.speed` | Oyun hızı | Game speed |
| `settings.speedSlow` | Yavaş | Slow |
| `settings.speedNormal` | Normal | Normal |
| `settings.speedFast` | Hızlı | Fast |
| `settings.speedSlowDetail` | Bilgisayar düşünürken acele etmez. | The computer takes its time. |
| `settings.language` | Dil | Language |
| `settings.languageSystem` | Telefon dili | Phone language |
| `settings.sound` | Sesler | Sounds |
| `settings.haptics` | Titreşim | Vibration |
| `settings.tutorialAgain` | Oyunu baştan anlat | Show me how to play again |
| `settings.rules` | Kurallar | Rules |
| `settings.version` | Sürüm %@ | Version %@ |
| `tutorial.title` | Nasıl Oynanır | How to Play |
| `tutorial.start` | Öğretici oyunu başlat | Start the practice hand |
| `tutorial.step1` | Bunlar sizin kartlarınız. İstediğiniz zaman parmağınızla sürükleyip yerlerini değiştirebilirsiniz. | These are your cards. You can drag them into any order you like. |
| `tutorial.step2` | Her elin bir hedefi var. Bu elde bir üçlü küt ve bir üçlü seri gerekiyor. | Every hand has a goal. This one needs one set of three and one run of three. |
| `tutorial.step3` | Sıra sizde. Önce bir kart çekin: kapalı desteden ya da yerdeki karttan. | It is your turn. First draw a card: from the pile or from the table. |
| `tutorial.step4` | Kartlarınızı tek dokunuşla düzenleyebilirim. Deneyin. | I can tidy your cards with one tap. Give it a try. |
| `tutorial.step5` | Açılışınız hazır olduğunda burası sararır ve size söyler. | When you are ready to open, this turns gold and tells you. |
| `tutorial.step6` | Grupları burada görüyorsunuz. “Masaya aç” deyince kartlar masaya gider. | Here are your groups. “Put on the table” sends them out. |
| `tutorial.step7` | Son olarak bir kart atın, sıra diğer oyuncuya geçsin. Hepsi bu kadar! | Finally discard one card and the turn passes. That is all! |
| `tutorial.done` | Hazırsınız! | You are ready! |
| `tutorial.playReal` | Gerçek oyuna başla | Start a real game |
| `rules.title` | Kurallar | Rules |
| `rules.goalTitle` | Oyunun amacı | The goal |
| `rules.goalBody` | Her elde o elin istediği grupları toplayıp masaya açmaya, sonra elinizdeki kartları bitirmeye çalışırsınız. En düşük puanla biten kazanır. | Each hand you collect the groups that hand asks for, put them on the table, then run out of cards. The lowest score wins. |
| `rules.setTitle` | Küt nedir? | What is a set? |
| `rules.setBody` | Aynı sayıdan, farklı işaretten üç ya da daha çok kart. | Three or more cards of the same rank, in different suits. |
| `rules.runTitle` | Seri nedir? | What is a run? |
| `rules.runBody` | Aynı işaretten, arka arkaya gelen üç ya da daha çok kart. | Three or more cards of the same suit in a row. |
| `rules.pairTitle` | Çift nedir? | What is a pair? |
| `rules.pairBody` | Aynı sayıdan iki kart. | Two cards of the same rank. |
| `rules.turnTitle` | Bir tur nasıl geçer? | How a turn goes |
| `rules.turnBody` | Önce bir kart çekersiniz, sonra isterseniz açar ya da masadaki gruplara kart eklersiniz, en sonunda bir kart atarsınız. | First you draw a card, then you may open or add to groups on the table, and finally you discard one card. |
| `rules.openTitle` | Açmak | Opening |
| `rules.openBody` | İlk turda kimse açamaz. İlk açılışta joker kullanılamaz. | Nobody can open on the first round. You cannot use a joker in your first meld. |
| `rules.layOffTitle` | İşlemek | Adding to groups |
| `rules.layOffBody` | Açtıktan bir tur sonra, masadaki gruplara kart ekleyebilirsiniz. | One turn after you open, you can add cards to any group on the table. |
| `rules.claimTitle` | Ortadan almak | Taking out of turn |
| `rules.claimBody` | Sıranız gelmeden atılan kartı alabilirsiniz; karşılığında bir kart daha çekersiniz. El başına en çok dört kez. | You may take the discarded card out of turn; you then draw one extra card. Up to four times a hand. |
| `rules.jokerTitle` | Joker | Joker |
| `rules.jokerBody` | Joker her kartın yerini tutar, 25 puandır. Masadaki bir jokerin yerine gerçek kartı koyup jokeri alabilirsiniz. | A joker stands for any card and is worth 25 points. You can swap a real card for a joker on the table and take it. |
| `rules.scoreTitle` | Puanlar | Scoring |
| `rules.scoreBody` | As 11, vale/kız/papaz 10, joker 25 puandır. Açamayan oyuncu 100 puan ceza alır. Jokerle biten elde puanlar iki katına çıkar. | Ace 11, jack/queen/king 10, joker 25. A player who never opened takes a 100-point penalty. Finishing on a joker doubles everyone’s points. |
| `rules.handsTitle` | El listesi | The hands |
| `online.title` | Arkadaşlarla Oyna | Play with Friends |
| `online.needLogin` | Arkadaşlarınızla oynamak için Apple ya da Google ile giriş yapın. | Sign in with Apple or Google to play with friends. |
| `online.quick` | Rastgele oda bul | Find a random table |
| `online.createRoom` | Oda Kur | Create a Table |
| `online.joinRoom` | Koda Katıl | Join with a Code |
| `online.code` | Oda kodu | Table code |
| `online.share` | Arkadaşını davet et | Invite a friend |
| `online.shareText` | Bir El Daha’da odama katıl! Kod: %@ | Join my table in Bir El Daha! Code: %@ |
| `online.lobby` | Lobi | Lobby |
| `online.players` | Oyuncular (%1$d/%2$d) | Players (%1$d/%2$d) |
| `online.addBot` | Bilgisayar ekle | Add a computer player |
| `online.fillBots` | Boş yerleri bilgisayar doldursun | Fill empty seats with computers |
| `online.start` | Oyunu Başlat | Start Game |
| `online.waitHost` | Oyunun başlaması bekleniyor… | Waiting for the game to start… |
| `online.minPlayers` | En az 3 oyuncu gerekir. | At least 3 players are needed. |
| `online.leave` | Odadan ayrıl | Leave the table |
| `online.host` | ev sahibi | host |
| `online.moreTime` | Biraz daha zaman ver | Give me more time |
| `online.timeLeft` | %d saniye | %d seconds |
| `online.publicRoom` | Herkese açık | Open to everyone |

Rule-set names are looked up with `L10n.ruleSetName(id)` (keys `ruleset.<id>`); never display `RuleSet.name` directly.

### 9.3 Game table (TABLE screens)

| Key | Türkçe | English |
|---|---|---|
| `game.handOf` | El %1$d / %2$d | Hand %1$d of %2$d |
| `game.goal` | Bu el: %@ | This hand: %@ |
| `game.exit` | Çık | Leave |
| `game.exitTitle` | Oyundan çıkılsın mı? | Leave the game? |
| `game.exitBody` | Oyun kaydedilir, sonra devam edebilirsiniz. | The game is saved; you can continue later. |
| `game.exitStay` | Oyuna dön | Stay in the game |
| `game.help` | Yardım | Help |
| `game.helpThisHand` | Bu elde ne gerekiyor? | What does this hand need? |
| `game.helpHowTo` | Nasıl oynanır? | How to play |
| `game.helpTutorial` | Baştan anlat | Show me again |
| `game.scoreboard` | Puan Tablosu | Scoreboard |
| `game.step.draw` | Çek | Draw |
| `game.step.meld` | Aç / İşle | Meld |
| `game.step.discard` | At | Discard |
| `game.drawDeck` | Desteden çek | Draw from the pile |
| `game.drawDeckCount` | %d kart kaldı | %d cards left |
| `game.drawDiscard` | Yerden al (%@) | Take %@ from the table |
| `game.claim` | Ortadan al (%@) | Take %@ out of turn |
| `game.claimDetail` | +1 kart çekersiniz | You draw +1 card |
| `game.claimLeft` | %d hakkınız kaldı | %d left |
| `game.showOpening` | Açılışı göster | Show me my opening |
| `game.arrangeMyself` | Kendim dizeyim | Let me arrange it |
| `game.discardCard` | %@ kartını at | Discard %@ |
| `game.deselect` | Vazgeç | Cancel |
| `coach.yourTurnDraw` | Sıra sizde. Bir kart çekin. | Your turn. Draw a card. |
| `coach.drawHelp` | Kapalı desteden ya da yerdeki karttan alabilirsiniz. | Take one from the pile or the discarded card. |
| `coach.otherTurn` | %@ oynuyor… | %@ is playing… |
| `coach.arrange` | İsterseniz kartlarınızı düzenleyin, sonra oynayın. | Arrange your cards if you like, then play. |
| `coach.openReady` | Açılışınız hazır! Göstereyim mi? | You can open! Shall I show you? |
| `coach.openMissing` | Bu el için gereken: %@ | This hand needs: %@ |
| `coach.openMissingOne` | %@ için bir kart eksik. | One card short of %@. |
| `coach.cannotOpenYet` | Açmak için bir tur daha beklemelisiniz. | You must wait one more turn before opening. |
| `coach.opened` | Açtınız! İsterseniz masaya kart ekleyin, sonra bir kart atın. | You are open! Add cards to the table if you like, then discard. |
| `coach.layOffAvailable` | Elinizdeki bir kart masadaki bir gruba uyuyor. | One of your cards fits a group on the table. |
| `coach.layOffWait` | Açtıktan bir tur sonra masaya kart ekleyebilirsiniz. | You can add to the table one turn after opening. |
| `coach.pickTarget` | Kartı eklemek için yeşil çerçeveli gruba dokunun. | Tap a green-framed group to add the card. |
| `coach.discardPrompt` | Sırayı bitirmek için bir kart atın. | Discard one card to end your turn. |
| `coach.discardConfirm` | %@ kartını atmak için düğmeye dokunun. | Tap the button to discard %@. |
| `coach.jokerWarning` | Joker atıyorsunuz — emin misiniz? | You are discarding a joker — are you sure? |
| `coach.jokerFrozen` | Jokeri aldınız. Bu jokeri bu turda kullanamazsınız. | You took the joker. You cannot use it this turn. |
| `coach.claimOffer` | %@ kartını ortadan alabilirsiniz. | You can take %@ out of turn. |
| `coach.turnDone` | Tamam. Şimdi %@ oynuyor. | Done. %@ is playing now. |
| `coach.nothingToUndo` | Geri alınacak bir hamle yok. | There is nothing to undo. |
| `coach.undoneTurn` | Turunuz başa alındı. | Your turn has been taken back. |
| `coach.noUndoOnline` | Oynanan hamleler geri alınamaz, ama kartlarınızın sırasını değiştirebilirsiniz. | Played moves cannot be taken back, but you can still rearrange your cards. |
| `coach.autoArranged` | Kartlarınızı grupladım. | I have grouped your cards. |
| `coach.noHint` | Şimdilik önerecek bir şey yok, bir kart atabilirsiniz. | Nothing to suggest right now; you can discard a card. |
| `hand.title` | ELİNİZ (%d kart) | YOUR HAND (%d cards) |
| `hand.sort` | Sırala | Sort |
| `hand.sortByRank` | Sayıya göre | By number |
| `hand.sortBySuit` | Renge göre | By suit |
| `hand.autoArrange` | Otomatik Diz | Tidy Up |
| `hand.hint` | İpucu | Hint |
| `hand.moveLeft` | Sola taşı | Move left |
| `hand.moveRight` | Sağa taşı | Move right |
| `hand.newBadge` | yeni | new |
| `hand.inTray` | tepside | in tray |
| `tray.title` | Açılış Tepsisi | Opening Tray |
| `tray.needed` | Bu el için gereken: | This hand needs: |
| `tray.groupN` | %d. grup | Group %d |
| `tray.newGroup` | Yeni grup | New group |
| `tray.help` | Yardım et | Help me |
| `tray.ok` | %@ — tamam | %@ — good |
| `tray.needMore` | bir kart daha lazım | one more card needed |
| `tray.invalid` | bu kartlar birlikte olmaz | these cards do not go together |
| `tray.invalidRun` | aynı işaretten sıralı olmalı | a run must be the same suit, in order |
| `tray.invalidSet` | aynı sayıdan, farklı işaretten olmalı | a set must be the same number, different suits |
| `tray.put` | Masaya aç | Put on the table |
| `tray.cannotYet` | %@ eksik | %@ still missing |
| `tray.goOutRule` | Tüm kartlarınız gruplara girmeli, en fazla bir kart atabilirsiniz. | Every card must be in a group; you may discard at most one. |
| `tray.discardSlot` | atılacak kart | card to discard |
| `tray.finishHand` | Elimi bitir | Finish my hand |
| `table.title` | MASA | TABLE |
| `table.empty` | Masa boş — henüz kimse açmadı. | The table is empty — nobody has opened yet. |
| `table.mine` | Sizin gruplarınız | Your groups |
| `table.ofPlayer` | %@ grupları | %@’s groups |  ← pass `L10n.possessive(name)`
| `table.summary` | Masada %d grup var — görmek için dokunun | %d groups on the table — tap to see |
| `table.addHere` | Buraya eklenebilir | Can be added here |
| `table.frontOrBack` | Nereye eklensin? | Where should it go? |
| `table.toFront` | Başa eklensin | At the front |
| `table.toBack` | Sona eklensin | At the back |
| `opp.opened` | açtı | opened |
| `opp.playing` | oynuyor | playing |
| `result.handOver` | El bitti | Hand over |
| `result.winner` | %@ eli bitirdi | %@ went out |
| `result.winnerYou` | Elinizi bitirdiniz! | You went out! |
| `result.draw` | El berabere bitti | The hand ended in a draw |
| `result.doubleJoker` | Jokerle bitti — puanlar iki katı | Finished on a joker — points are doubled |
| `result.doubleGoOut` | Arabitiş — puanlar iki katı | Went out from the hand — points are doubled |
| `result.doubleNobody` | Kimse açamadı — puanlar iki katı | Nobody opened — points are doubled |
| `result.deckEmpty` | Deste bitti; en az puanlı el kazandı | The pile ran out; the smallest hand wins |
| `result.notOpened` | +%d açamadı | +%d did not open |
| `result.next` | Sonraki El | Next Hand |
| `result.waitHost` | Ev sahibinin devam etmesi bekleniyor… | Waiting for the host to continue… |
| `result.gameOver` | Oyun bitti | Game over |
| `result.champion` | Kazanan: %@ | Winner: %@ |
| `result.lowestWins` | En düşük puan kazanır | The lowest score wins |
| `result.playAgain` | Yeniden Oyna | Play Again |
| `result.home` | Ana Sayfa | Home |
| `score.title` | Puan Tablosu | Scoreboard |
| `score.hand` | %d. el | Hand %d |
| `score.total` | Toplam | Total |
| `score.tapRow` | Bir ele dokunun, ayrıntısını gösterelim. | Tap a hand to see the details. |
| `score.detailTitle` | %d. el ayrıntısı | Hand %d in detail |
| `score.remaining` | Elinde kalanlar | Cards left |
| `game.skipClaim` | Beklemeden devam | Continue now |
| `contract.goOut` | Arabitiş — tüm el tek seferde | Go out from your hand in one move |
| `table.swapJoker` | Jokeri alın, yerine bu kartı koyun | Take the joker and leave this card |
| `ruleset.klasik-13` | Klasik (13 el) | Classic (13 hands) |
| `ruleset.kolay-set-16` | Kolay Set (16 el) | Easy Set (16 hands) |
| `ruleset.zor-set-1` | Zor Set 1 (14 el) | Hard Set 1 (14 hands) |
| `ruleset.zor-set-2` | Zor Set 2 (17 el) | Hard Set 2 (17 hands) |
| `error.roomNotFound` | Oda bulunamadı. | Room not found. |
| `error.roomFull` | Oda dolu. | The room is full. |
| `error.gameStarted` | Oyun çoktan başladı. | The game has already started. |
| `error.notConfigured` | Online giriş henüz yapılandırılmadı. GoogleService-Info.plist dosyasını App klasörüne ekleyin (README'ye bakın). | Online sign-in is not set up yet. Add GoogleService-Info.plist to the App folder (see the README). |
| `error.appleIncomplete` | Apple girişi tamamlanamadı. | Apple sign-in could not be completed. |

---

## 10. What is deleted

| Removed | Replaced by |
|---|---|
| `Öner` / `Grup` / `Aç` / `At` button row | coach banner + one-action stage + opening tray (§4.4) |
| `staged` gold text capsules, `dimmed` cards | real cards in tray plates, “tepside” ribbon (§4.4) |
| fading 2.5 s toast | persistent `BannerMessage` in the coach banner (§6.7) |
| “Nereye işlensin?” verb dialog | two pictures (§4.4) |
| 1.8 s “Ortadan Al” that shifts the layout | reserved slot, 8 s window, countdown ring (§4.4) |
| 75 s auto-play of a human turn | no offline timer; online 180 s + forced draw only (§6.7) |
| `xmark.circle.fill` exit, `list.number` scoreboard | labelled `Çık` and `Puan Tablosu` buttons |
| horizontal scrolling hand | 2–3 row grid, everything visible (§5.1) |
| `🤖` prefix | the word **Bilgisayar** |
| `🃏` emoji joker | drawn joker mark |
| `.preferredColorScheme(.dark)` felt-everywhere UI | warm light paper screens + green felt table only |
| `sen` forms throughout | `siz` forms throughout |
