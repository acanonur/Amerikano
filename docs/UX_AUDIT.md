# Amerikano / Küt — UX Audit & Redesign Spec

**Owner:** UX lead (this document is the spec; implementers own the Swift files)
**Audience:** every agent touching `App/Views/*`, `App/Session/*`, `Packages/AmerikanoCore`
**Primary user:** emekli hanımlar — retired Turkish ladies, 60–80, phone held in one hand, reading glasses,
reduced near vision, less precise touch, low tolerance for “what did I just do?” moments, zero tolerance for jargon.
**Sources:** `App/Views/GameView.swift`, `App/Views/Theme.swift`, `App/Views/HomeView.swift`,
`App/Session/GameSession.swift`, `Packages/AmerikanoCore/*`, and the benchmarking report
(`/private/tmp/.../scratchpad/report.txt`).

---

## 0. The one rule

> **At every moment the screen must answer, in one short Turkish sentence and in letters she can read
> from 40 cm without glasses: “Şimdi ne yapmalıyım?” — and the thing she must tap must be the biggest,
> brightest thing on screen.**

Everything below is a consequence of that rule. Second rule: **nothing irreversible happens without a
second, deliberate tap — and everything that is reversible has a visible “Geri al”.**

---

## 1. Prioritised list of current problems

Severity: **P0** = blocks or frightens the target user, fix before anything else. **P1** = causes repeated
frustration. **P2** = polish / retention.

### P0 — Legibility and touch

| # | Problem | Where | Fix |
|---|---|---|---|
| 1 | **Table melds are rendered at `width: 32` with `-16` overlap** → ~16 pt of each card is visible. The opened groups (the whole point of the game) are literally unreadable. | `Theme.swift:81` (`MeldView`) | Meld cards ≥ 56 pt wide, overlap ≤ 40 % of width, group in a bordered card with a big label (“Üçlü küt — 7♠ 7♥ 7♣”). |
| 2 | **Hand cards are 54 pt wide with `-20` overlap** → 34 pt visible, rank glyph centred so it is clipped by the neighbour. | `GameView.swift:218`, `Theme.swift:11-45` | Hand cards 92–100 pt wide (Normal) / 116 pt (Büyük kart), overlap ≤ 42 % , **rank + suit repeated in the top-left corner at ≥ 34 pt** so overlapped cards still read. |
| 3 | **Draw pile / discard pile are 48×68 tap targets** and the only hint is 11 pt text (“Deste”, “Yer”). | `GameView.swift:127-146` | Two big cards ≥ 96 pt wide with a full-width labelled button under each: “Kapalı desteden çek” / “Yerden al (7♥)”. Minimum hit box 56×56 everywhere, 72 pt for primary actions. |
| 4 | **Sort buttons are 11 pt plain text** (`Sayıya göre` / `Renge göre`) in the hand header — a ~20 pt tall target in the busiest strip of the screen. | `GameView.swift:213-214` | Two 56 pt-tall labelled buttons with icon **and** word, plus “Otomatik diz”. |
| 5 | **Low-contrast text everywhere**: `white.opacity(0.6/0.7)` on the green felt, gold on `white.opacity(0.25)`. Fails 4.5:1 for body text. | `GameView.swift:72,92,105,136,145,156`, `Theme.swift` | Contrast tokens (§5). No text below `opacity(0.9)`; secondary text becomes a lighter ink colour, not a transparent white. |
| 6 | **Everything is `.caption` / `.caption2` / `.footnote`** — status, log, opponent info, sort, pile labels, scoreboard rows. | throughout `GameView.swift`, `ScoreboardView` | Minimum 17 pt for any text she must read; 20–28 pt for status and scores. Dynamic Type support up to XXL. |

### P0 — Comprehension and agency

| # | Problem | Where | Fix |
|---|---|---|---|
| 7 | **“Öner / Grup / Aç / At” — four abbreviated, jargon-y buttons crammed in one row**, always visible, all looking equally important, with no explanation of what any of them does. `Grup` is an app concept the game does not have. | `GameView.swift:184-204` | Replace with **one primary action at a time** (§2) plus a hand toolbar. Words, not abbreviations: “Elimi masaya aç”, “Bu kartı at”, “Yardım et”. |
| 8 | **The staging model (`selected` → `staged` → `Aç`) is invisible.** Cards dim to 45 % when staged (`dimmed`), the staged groups show only as tiny gold text capsules in a horizontal scroller. She cannot tell where her cards went. | `GameView.swift:8-13,167-180,220` | A physical **“Açılış tepsisi” (opening tray)**: real cards, full size, in bordered groups, directly above the hand, with the contract checklist next to it (§4). |
| 9 | **Nothing tells her what the contract needs or what she is missing.** The header shows the contract name (“Üçlü küt + üçlü seri”) in 15 pt and then either “Açabilirsin” (even when she has nothing) or “İlk turda açılamaz”. | `GameView.swift:67-80` | Persistent **contract checklist** with ✓ / ✗ per requirement, in plain words: “Aynı sayıdan 3 kart ✓ / Aynı renkten sıralı 3 kart — 1 kart eksik”. |
| 10 | **No undo, anywhere.** Every tap commits to the engine immediately. A mis-tap on a card = that card is gone forever. The single most-praised feature in the benchmark set is free unlimited undo. | `GameView.swift:300-304`, `GameSession.swift:56` | Snapshot undo in `HostSession` (GameState is a value type — a `[GameState]` stack is ~free). Undo the whole current turn offline; local-tray undo online (§3.6). |
| 11 | **Errors arrive as a 2.5-second toast that fades**, and several are scoldings for things the UI allowed (“Önce işlenecek tek bir kart seç.”, “Bu kart oraya işlenemez.”). | `GameSession.swift:19-23`, `GameView.swift:276-289` | Prevent instead of scold: highlight only what is legal, dim the rest. When a message is needed, show it in the persistent status banner, not a fading toast, and phrase it as guidance. |
| 12 | **The lay-off dialog is pure jargon**: “Nereye işlensin?” → “Başa ekle / Sona ekle / Küte ekle / Jokerle değiştir (jokeri al)”. | `GameView.swift:30-36,291-298` | Most cases have exactly one option — do it with a visible animation, no dialog. When there are two, show the two *pictures* (the meld with the card at the front vs. at the back), not two verbs. |
| 13 | **“Ortadan Al” appears for 1.8 seconds** and then vanishes, and its appearance shifts the whole pile row sideways. A 70-year-old will never hit it; she will only notice the layout jumping. | `GameSession.swift:35,120-126`, `GameView.swift:147-152` | Reserve the space permanently. Claim window ≥ 6 s (configurable, default “Rahat”), with a big button and a visible countdown ring. Missing it must never feel like a punishment. |
| 14 | **Online mode auto-plays her turn after 75 s** (`autoPlayTurn`) — the exact “the app throws the King for you” complaint from the report — and auto-advances the hand result after 15 s. | `GameSession.swift:38,115,133-134,150-163` | No auto-play of a real choice. Offline: no timer at all. Online: default 180 s, warning at 30 s with a “Biraz daha zaman ver” button; on timeout play only the *forced* move (draw), never a discard/open. Hand result advances only on tap. |

### P0 — Trust

| # | Problem | Where | Fix |
|---|---|---|---|
| 15 | **No autosave.** The game lives in `HostSession.state` in memory. A phone call, a low-memory kill, or the Home button loses a 16-hand game. The direct competitor died of exactly this. | `GameSession.swift:28-56` | Persist `GameState` (it is `Codable`) on every `changed()` to a file; “Devam et” on the home screen. |
| 16 | **No statement that deals are random**, no difficulty explanation, no hint. The #2 cause of 1-star reviews in this category is “the AI cheats”. | — | One sentence on the home screen and in the rules: “Kartlar her elde rastgele dağıtılır. Bilgisayar senin kartlarını görmez.” Plus “Yardım et” which explains *its* reasoning. |

### P1 — Flow and information

| # | Problem | Where | Fix |
|---|---|---|---|
| 17 | Hand is a **horizontal `ScrollView`** — with 13–15 cards, part of the hand is off-screen with no affordance; scrolling with an imprecise finger also drags cards. | `GameView.swift:217-225` | Two rows, no scrolling, on phone portrait. Every card always visible. |
| 18 | **`tableMelds` takes `maxHeight: .infinity`** and squeezes the hand — the most important region gets the leftovers. | `GameView.swift:101-125,50-58` | Fixed proportions: hand + primary action ≥ 45 % of the screen height; table area scrolls internally. |
| 19 | The **log line** (`s.log.last`) is 11 pt, right-aligned, and is the only record of what just happened (“Ayşe ortadan aldı (7♥)”). | `GameView.swift:156` | Turn into a readable “Son hamleler” strip (17 pt, 2 lines) plus a full history sheet. |
| 20 | **Scoreboard is behind an unlabeled `list.number` icon**, renders as a `.caption` grid in a two-axis scroll view, and shows no per-hand detail (who finished, ×2 and why, who could not open). The report says a good scoreboard is the *proven core need* of this game. | `GameView.swift:77,342-371` | “Puan Tablosu” labelled button; big rows; per-hand detail sheet showing the doubling reason (`HandResult.reason`, `multiplier`) and the 100-point not-opened penalty explicitly. |
| 21 | **No settings screen at all** — no card size, no four-colour deck, no speed, no language, no left-handed layout, no sound. | — | `SettingsView` (§5). |
| 22 | **No tutorial.** `RulesView` is the “long rules sheet” the report explicitly calls a failure mode, and it is a `List` of `Text` at default size. | `HomeView.swift:121-140` | Interactive first-hand walkthrough, one concept at a time, skippable, re-findable from the in-game “?” button. Rules screen rewritten as illustrated cards with real card pictures. |
| 23 | **Rule options are Steppers/Pickers with engine vocabulary** (“Ortadan alma hakkı: 4”, “Açamama cezası: 100”) on the first screen a new player sees. | `HomeView.swift:106-119` | Default everything. One “Kolay / Normal” choice up front; move the rest behind “Gelişmiş ayarlar”. |
| 24 | `Text(p.isBot ? "🤖 \(p.name)" : p.name)` — a robot emoji is the only signal that an opponent is not human; names are `lineLimit(1)` at 11 pt. | `GameView.swift:86,321` | Avatar + name at 17 pt + the word “Bilgisayar”. |
| 25 | `orderedHand` **silently re-sorts** when a card is added (the new card lands at `1000 + offset`, i.e. at the end) but any sort button rewrites the whole order — her manual arrangement is destroyed by one tap with no undo. | `GameView.swift:230-236,213-214` | Sorting is undoable; the drawn card arrives in a highlighted slot and never re-sorts the rest (§3.7). |
| 26 | Exit is an **unlabeled `xmark.circle.fill`** sitting 8 pt from the hand-status text. | `GameView.swift:69` | Labelled “Çık” button in a corner, well separated, keeps its confirmation dialog. |

### P2 — Polish

27. No haptics, no sound, no card-deal animation — nothing confirms a tap landed.
28. No VoiceOver labels; `CardView` renders glyphs only. A blind-accessible card game is a small niche with high loyalty (report §B).
29. Face cards are text glyphs (`J/Q/K`) — no pips, no figures; fine, but the joker (`🃏` emoji at `width*0.5`) renders inconsistently across iOS versions.
30. No iPad layout (`FlowLayout` and the fixed paddings assume a phone), no landscape.
31. Home screen title is a raw `Text("Amerikano")` — will need the final game name + logo token (owned by the branding agent).
32. `.animation(.default, value: session.toast)` is the only animation in the app; card movements teleport, so she cannot see *what* moved.

---

## 2. The ideal turn — what Ayla Hanım (70) sees and taps

Layout, phone portrait, top → bottom:

```
┌──────────────────────────────────────────────┐
│ Çık        El 3/16 · Üçlü küt + üçlü seri  ? │   44 pt bar, 17 pt text
├──────────────────────────────────────────────┤
│  Ayşe 8 kart   ● Mehmet 11 kart   Zeynep 9   │   opponents, 17 pt, active one glows
├──────────────────────────────────────────────┤
│  MASA — açılmış gruplar (kaydırılabilir)     │   cards ≥ 56 pt
├──────────────────────────────────────────────┤
│ ★  SIRA SENDE — Bir kart çek.                │   STATUS BANNER: 22 pt bold, always present
├──────────────────────────────────────────────┤
│   ┌────────┐        ┌────────┐               │
│   │ kapalı │        │  7 ♥   │               │   96 pt cards
│   └────────┘        └────────┘               │
│  [ Desteden çek ]  [ Yerden al ]             │   two 72 pt buttons, words
├──────────────────────────────────────────────┤
│ [ Sırala ▾ ] [ Otomatik diz ] [ ↶ Geri al ]  │   hand toolbar, 56 pt
│  ELİN (13)                                   │
│  ┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐                │   two rows, 92 pt cards,
│  ┌──┐┌──┐┌──┐┌──┐┌──┐┌──┐                    │   corner index ≥ 34 pt
└──────────────────────────────────────────────┘
```

The **status banner is the spine of the UI**. It always shows one sentence and is the only place errors,
prompts and confirmations appear. Under it sits **the primary action zone**, whose content changes with
the phase — never more than two choices.

### Step 1 — Çekme (phase `.draw`)

* Banner: **“Sıra sende. Bir kart çek.”** (not her turn: “Ayşe oynuyor…” + a calm pulsing dot; no countdown.)
* Exactly two things are tappable: the closed deck and the discard card. Both are large, both are outlined
  in gold, both have a word-label button under them. The discard button names the card: **“Yerden al (7♥)”**.
* If she is claim-eligible, a third full-width button appears in a **permanently reserved slot**:
  **“Ortadan al (7♥) — +1 kart çekersin”** with a countdown ring. It never shifts the layout.
* The drawn card animates from the pile into her hand and lands in a **highlighted slot** with a “yeni”
  badge for 3 seconds. Nothing else in her hand moves.

### Step 2 — Elini düzenle (optional, any time during `.play`)

* Banner: **“İstersen kartlarını düzenle, sonra oyna.”**
* Toolbar: `Sırala ▾` (Sayıya göre / Renge göre), `Otomatik diz`, `Geri al`. See §3.

### Step 3 — Açma (phase `.play`, `!opened`, `canOpenNow`)

* The app runs `Solver.findOpening` **automatically in the background on every hand change**. Two cases:
  * **Opening is possible** → the banner turns gold and becomes a button:
    **“Açılışın hazır! Göster”** → the tray fills with the suggested groups and a single big
    **“Masaya aç”** button (§4).
  * **Not possible yet** → banner: **“Bu el için gereken: aynı sayıdan 3 kart ✓ · sıralı 3 kart ✗ (1 kart eksik)”**
    — information, never a disabled mystery button.
* If she has not yet taken 2 turns: **“Açmak için bir tur daha beklemelisin.”** (positive, explains when — not
  the current bare “İlk turda açılamaz”.)

### Step 4 — İşleme / lay off (phase `.play`, `opened`, `canLayOff`)

* She taps a card in her hand → it lifts, and **every meld on the table that accepts it gets a thick green
  border and a “+” badge**; everything else dims. This is `Meld.options(for:)` driven and removes every
  error path in `tapMeld`.
* She taps the highlighted group → the card flies into it. One option ⇒ no dialog. Two options ⇒ a sheet
  showing the **two resulting groups as pictures** with the card in place, tap the picture you want.
* Joker swap is never silent: **“Jokeri aldın. Bu jokeri bu turda kullanamazsın.”** in the banner (matches
  `frozenJokers`).
* Banner while opened: **“İstersen masadaki gruplara kart ekle, sonra bir kart at.”**

### Step 5 — Atma (ends her turn)

* Banner: **“Sırayı bitirmek için bir kart at.”**
* She taps a card → it lifts out of the fan and the primary button becomes **“7♥ kartını at”** (names the card).
  A second, deliberate tap commits. **Two taps, always** — this is the only irreversible action in a turn.
* Extra guard: if the selected card is a joker or would complete an opponent-visible group, a one-line
  warning appears **in the button area** (“Joker atıyorsun — emin misin?”), never as a blocking dialog.
* After the discard: **“Tamam. Şimdi Ayşe oynuyor.”** and `Geri al` stays available until the next player
  acts (offline).

### Step 6 — El sonu

* No auto-advance. Big panel: who finished, **why the points doubled in words** (“Jokerle bitti — puanlar
  iki katı”), each player’s hand points and, if applicable, “+100 açamadı”, then one button
  **“Sonraki el”**. A secondary “Puan tablosu” opens the full history.

---

## 3. Preparing the hand — the thing she actually spends her time on

This is the heart of Amerikano and today it is one 11 pt text button. Full spec:

### 3.1 The hand is a grid, not a scroller

Two rows, cards 92 pt (Normal) or 116 pt (Büyük), overlap max 42 %, no horizontal scrolling on phone
portrait. 15 cards (13 + drawn + claimed) must fit. Each card has a **top-left corner index**
(rank over suit, rank ≥ 34 pt) so overlapped cards remain identifiable. Tapping a card lifts it 24 pt and
widens the gap around it so the whole face is visible before any commitment.

### 3.2 Drag to reorder — with a real insertion indicator

* Long-press is **not** required. A drag that moves > 12 pt starts the reorder; a tap selects. (Long-press
  for reorder is a known problem for users with tremor.)
* While dragging, the card follows the finger at 1.1× scale with a shadow, and a **6 pt gold vertical bar
  with a small downward triangle** shows exactly where it will land; neighbouring cards slide apart to open
  a real gap. The drop target is the gap, not the card, and its hit region is ±40 pt.
* Dropping outside the hand area returns the card home with a spring — dragging can never lose a card.
* Reordering is local-only (`order: [Int]` today) and always undoable.

### 3.3 One-tap sorting

`Sırala ▾` opens a 3-item menu with 56 pt rows — or, if space allows, render as two direct buttons:

* **“Sayıya göre”** — 7♠ 7♥ 7♦ 8♣ 8♥ … (groups sets together; jokers at the end)
* **“Renge göre”** — ♠ ascending, ♥ ascending, … (groups runs together; jokers at the end)

Sorting **animates** card by card (staggered 30 ms) so she sees her hand rearrange rather than teleport, and
it pushes an undo entry.

### 3.4 “Otomatik diz” — the flagship feature

One tap. The app finds the most promising groups in her hand and **lays the hand out with visible gaps
between the groups**:

```
[ 7♠ 7♥ 7♣ ]   [ 4♦ 5♦ 6♦ ]   [ 🃏 ]   [ K♠ 2♥ 9♣ J♦ ]
  üçlü küt       üçlü seri      joker      tek kartlar
```

* Implementation: reuse `Solver.candidates(kind:size:from:config:)` greedily — take the highest-value
  non-overlapping groups (prefer groups the current contract needs, then longest, then highest penalty
  value saved), then the leftovers sorted by suit. A thin `Solver.arrangeHand(hand:contract:config:)`
  helper belongs in `AmerikanoCore` so it is unit-testable.
* Each detected group gets a **soft rounded background plate and a small Turkish caption** under it
  (“üçlü küt”, “üçlü seri”, “ikili — bir kart lazım”). The captions teach the vocabulary passively, which
  is a large part of the tutorial job.
* A group that needs one more card to satisfy the contract shows a **dashed empty slot** with
  “1 kart eksik” — she instantly knows what to look for in the discard pile.
* Auto-arrange never changes which cards she holds. It is always undoable. It is offered again as a chip
  in the status banner after every draw: “Otomatik diz”.

### 3.5 Tap-to-move as a full alternative to dragging

Every drag has a tap equivalent, because dragging across a 92 pt card grid with an imprecise finger is
genuinely hard:

* Tap a card → it lifts and the toolbar gains **“← Sola taşı” / “Sağa taşı →”** (56 pt each), moving it one
  position per tap. Hold to repeat.
* Or: tap a card, then tap the **gap** between two other cards → the card moves there.
* The same select-then-tap-destination model is used for melding (tap card, tap table group) and for the
  opening tray (tap card, tap group) — **one interaction model for the entire game**.

### 3.6 Undo

* Toolbar button **“↶ Geri al”**, always visible, 56 pt, never disabled silently — when there is nothing to
  undo it says so in the banner.
* Scope, offline: `HostSession` keeps `history: [GameState]` (GameState is a `Codable` value type, so this is
  a push before each successful `apply`). Undo pops back to the **start of her current turn**, including the
  bots’ intermediate moves if they have already run, and is offered until the next human-visible event.
  Cheap, and it matches how she thinks (“I want to take my move back”).
* Scope, online: undo covers local arrangement and the tray only; committed moves cannot be taken back and
  the button explains that in one sentence rather than disappearing.
* Local arrangement undo (order, sort, auto-arrange, tray edits) is a separate lightweight stack that is
  always available in both modes.

### 3.7 Never move cards under her finger

* A newly drawn/claimed card is appended to the **end** of her chosen order with a “yeni” badge — the rest
  of the hand does not move.
* No automatic sorting ever happens on its own, at any point, including at the start of a hand (the deal
  itself may be sorted once by suit — that is the expected starting state).
* Cards used in the tray stay visible in the hand with a “tepside” ribbon instead of fading to 45 % opacity
  — she must never wonder where a card went.

---

## 4. Opening the contract with the least possible effort

The current path is: select cards → “Grup” → select more → “Grup” → “Aç”, with an “Öner” button whose output
is a row of tiny gold text capsules. Replace with:

### 4.1 The guided path (default, 2 taps)

1. The app quietly runs `Solver.findOpening` (or `findGoOut` for Arabitiş) after every state change. The
   moment an opening exists, the status banner turns gold: **“Açılışın hazır! Göster”** with a gentle
   pulse and a soft chime (if sound is on).
2. Tap → the **opening tray** slides up over the table area: the suggested groups shown as **full-size real
   cards** in bordered plates, each captioned (“üçlü küt”, “üçlü seri”), the contract checklist above them
   all ticked green, and one very large gold button: **“Masaya aç”**. A secondary text button:
   **“Kendim seçeyim”**.
3. Tap “Masaya aç” → cards fly to the table, banner: **“Açtın! Bir kart atarak sırayı devret.”**

Never auto-commit: the suggestion is *shown*, she confirms. (Report: “never auto-commit when the player has
a real choice.”)

### 4.2 The manual path (always available, never punished)

* The tray is open and empty with a dashed **“1. grup”** plate. She taps cards in her hand; each one flies
  into the current plate. **“Yeni grup”** (56 pt) starts the next plate. Tapping a card inside a plate sends
  it back to the hand.
* Cards may also be dragged into a plate; the plate enlarges and glows when the finger is over it.
* Each plate live-validates via `Meld.make` and shows one of three states, in words:
  * ✅ **“üçlü küt — tamam”**
  * ⚠️ **“bir kart daha lazım”**
  * ❌ **“bu kartlar birlikte olmaz”** (with the reason: “aynı renkten sıralı olmalı”)
* Above the tray, the **contract checklist** ticks off requirements as plates become valid:
  `Üçlü küt ✓ · Üçlü seri ✗`. This is generated from `Contract.expanded`, in plain Turkish, never
  `"set3"`/`"run3"`.
* **“Masaya aç”** is enabled only when the checklist is complete — and when it is not, it is *visible* with
  the reason underneath (“Sıralı üçlü eksik”), not a mysterious grey button. The engine’s
  `invalidOpening` errors then become unreachable in practice.
* **“Yardım et”** inside the tray: fills the tray with the solver’s answer without committing, so the manual
  path can always be rescued.

### 4.3 Arabitiş / go-out hand

Same tray, but the checklist is: **“Elindeki tüm kartlar gruplara girmeli, en fazla 1 kart atabilirsin.”**
The leftover card is shown separately, labelled **“atılacak kart”**, and the button reads
**“Elimi bitir”**. `Solver.findGoOut`’s discard is pre-placed there.

### 4.4 Lay-off (after opening)

Covered in §2 step 4: select card → legal groups light up green with a “+” → tap. The ambiguous
`LayOffOption` case is resolved with two *pictures*, never with the words “Başa ekle / Sona ekle”.

---

## 5. Accessibility plan

### 5.1 Type and size

* Body text ≥ 17 pt, status banner 22 pt bold, scores 20 pt, card corner index ≥ 34 pt.
* Support Dynamic Type through `.accessibility(XXL)` using `@ScaledMetric` for text; card sizes come from the
  **“Kart boyutu: Normal / Büyük / Çok büyük”** setting instead (a 3-value scale: 92 / 108 / 124 pt), so the
  layout never breaks.
* No text in an icon-only control. Every button has a word. Icons are decorative.

### 5.2 Colour and contrast

* Text on felt ≥ 4.5:1; large text and borders ≥ 3:1. Kill every `white.opacity(0.6/0.7)` — use defined
  tokens (`Theme.ink`, `Theme.inkSoft`, `Theme.onFelt`) that are tested values, not transparencies.
* **Dört renkli deste (four-colour deck)** toggle, default **ON** for this audience:
  ♠ black, ♥ red, ♦ blue, ♣ green. The game has colour-based runs and two decks — this is the single
  cheapest comprehension win available.
* “Yüksek kontrast” toggle: white card faces, near-black ink, darker felt, thicker borders.
* Never encode state in colour alone: the active player also has a ▸ marker, legal melds also have a “+”
  badge, selected cards are also lifted and outlined.

### 5.3 Touch

* Minimum 56×56 pt for any control, 72 pt tall for primary actions, 12 pt minimum spacing between adjacent
  targets, 16 pt page gutters.
* Destructive/irreversible actions (discard, exit, leave online room) are two-step and physically far from
  frequent controls.
* **“Solak düzen” (left-handed)** toggle mirrors the action column.
* Drag threshold 12 pt, no long-press requirement anywhere; every drag has a tap equivalent (§3.5).

### 5.4 VoiceOver

* `CardView` gets `.accessibilityLabel("Maça As")` / `"Joker"` / `"Kapalı kart"` and, in the hand,
  `.accessibilityValue("seçili")` plus `.accessibilityHint("Oynamak için iki kez dokun")`.
* Melds: `"Üçlü küt: yedi maça, yedi kupa, yedi sinek. Buraya kart ekleyebilirsin."`
* The status banner is an `.accessibilityAddTraits(.updatesFrequently)` live region — every phase change is
  announced via `AccessibilityNotification.Announcement`.
* Group the hand with `.accessibilityElement(children: .contain)` and label it “Elin, 13 kart”.

### 5.5 Motion, time, sound

* **No countdown timers offline. No auto-play of a real choice. Ever.**
* **“Oyun hızı: Yavaş / Normal / Hızlı”** controlling the bot think-delay (currently hard-coded
  `0.7...1.3` s) and animation durations; default **Yavaş** for this audience.
* Honour `Reduce Motion`: cross-fades instead of flights, no pulsing.
* Optional soft sounds (deal, meld, win) and light haptics on every successful commit — confirmation that a
  tap landed matters a lot when the touch itself is uncertain. Both toggleable, on by default.

### 5.6 Language and orientation

* Full **Türkçe / English** with `Localizable.strings`; Turkish is the default and every string in
  `AmerikanoCore` error messages moves to keys too (they are currently Turkish literals inside the package).
* Plain Turkish everywhere, no app jargon: “grup”→“masaya açılan grup”, “işle”→“masadaki gruba ekle”,
  “stage”/“tray”→“açılış tepsisi”.
* Phone: portrait only. iPad: portrait + landscape, larger table area, hand in one row.

### 5.7 Safety net

* Autosave every state change; “Devam et” resumes after a crash or a phone call.
* Persist settings (card size, four-colour, speed, language, sound, left-handed) in `@AppStorage`.
* An always-present **“?”** in the top bar: “Bu elde ne gerekiyor?”, “Nasıl oynanır?”, “Baştan anlat”
  (re-run the interactive tutorial).
* First launch: interactive first-hand walkthrough — draw, arrange, open, lay off, discard, one concept at a
  time, skippable, and re-findable from “?”.

---

## 6. Implementation priority (suggested sequencing)

1. **P0-A Legibility pass** — `Theme.swift`: card sizes, corner indices, four-colour deck, contrast tokens,
   `PrimaryButtonStyle` at 72 pt; `MeldView` at 56 pt.
2. **P0-B Status banner + one-primary-action-at-a-time** — restructure `GameView.content`.
3. **P0-C Hand view** — two-row grid, drag-reorder with insertion indicator, sort, “Otomatik diz”,
   tap-to-move, local undo stack.
4. **P0-D Opening tray + contract checklist**, replacing `staged`/`selected`/`Öner`/`Grup`/`Aç`.
5. **P0-E Undo in `HostSession` + autosave.**
6. **P1 Settings, scoreboard/history rewrite, claim window, timer removal, lay-off highlighting.**
7. **P1 Tutorial + rules rewrite.**
8. **P2 Sound, haptics, VoiceOver, iPad/landscape, animations.**

## 7. Acceptance checks (use these to review every PR)

* Can a first-time 70-year-old complete a full turn without a single word of help? (draw → arrange → open →
  discard)
* Is there exactly one obviously-biggest thing to tap at any moment?
* Is every control ≥ 56 pt and labelled with a word?
* Can every non-committing action be undone, and is “Geri al” visible?
* Does any text sit below 17 pt or below 4.5:1 contrast?
* Does anything move, commit, or expire without her tapping it?
* Does the app ever say what she did wrong instead of preventing it?
* Is any English/technical word visible in the Turkish UI?
