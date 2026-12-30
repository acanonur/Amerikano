# Google Play listing — Bir El Daha

Every text that Play Console asks for, ready to copy and paste. `python3 Tools/check_store_listing.py` (also run in CI) checks the
lengths. The App Store has its own texts in `LISTING.md`; both describe the same game.

* Play Console → *Grow users* → *Store presence* → **Store listings** (menu names move now and then).
* **Default language:** Turkish (tr-TR). Add English (United States) as a translation.
* Google does not allow praise, rankings, prices or calls to action in the title, the short description and the pictures (“en iyi”,
  “ücretsiz”, “hemen indir”). The texts below follow that; keep it in mind when you change them.
* Only if you ever upload a build **without** online play (no `google-services.json`), delete the two bullets about random tables and
  friends and the sentence about signing in.

---

## Türkçe (tr-TR) — default

### App name (max 30)

```text
Bir El Daha: Amerikano Küt
```

### Short description (max 80)

```text
Amerikano (Küt) kâğıt oyunu: büyük kartlar, adım adım yönlendirme, acele yok.
```

### Full description (max 4000)

```text
Çayınız hazır, kartlar masada: Amerikano (Küt) telefonunuzda ve tabletinizde.

Bir El Daha, bilinen Amerikano kâğıt oyununu rahat oynanacak hâle getirir. Her elin hedefi belli: o elin istediği küt (aynı sayıdan kartlar) ve serileri (aynı işaretten ardışık kartlar) toplayın, masaya açın, elinizi bitirin. En düşük puan kazanır.

Herkes için rahat
• Büyük, net kartlar: üç boyut ve dört renkli deste seçeneği
• Her adımda ekranda “şimdi ne yapmalıyım?” sorusunun cevabı
• Takıldığınızda “İpucu” ve “Otomatik Diz”
• Turunuzu başa alan “Geri Al”
• Acele yok: bilgisayara karşı oynarken saat işlemez
• Kim ne attı, hep görünür: kartlar masada hareket eder, son hamle oyuncunun adının altında yazar
• Kaldığınız yerden devam: oyun her hamlede kaydedilir
• Küçük bir deneme eliyle adım adım öğreten rehber ve yazılı kurallar
• Telefonunuzun yazı boyutuna uyum ve TalkBack etiketleri

Nasıl oynamak isterseniz
• Bilgisayara karşı: 3 ila 5 kişilik masa; kolay, orta ve zor seviyeler
• Kısa oyun 4 el, orta oyun 8 el, uzun oyun bütün eller; sonunda “Bir El Daha” diyebilirsiniz
• Rastgele masa: tanımadığınız oyuncularla oynayın; kimse gelmezse yerlere bilgisayar oturur, uzun beklemezsiniz
• Arkadaşlarla: masa kurun, kodu paylaşın; kalan yerlere 1 ila 3 bilgisayar oyuncu ekleyin. iPhone kullanan arkadaşlarınız da aynı masaya oturabilir
• Dört farklı el listesi: Klasik (13 el), Kolay Set (16 el), Zor Set 1 (14 el), Zor Set 2 (17 el)
• Ortadan alma, joker değişimi, arabitiş ve açamama cezası gibi bildiğiniz kurallar; isterseniz değiştirin

Adil ve sakin
• Kartlar her elde rastgele dağıtılır, bilgisayar sizin kartlarınızı görmez
• Reklam yok, uygulama içi satın alma yok, bahis yok: puanlar yalnızca oyunun puanlarıdır
• Hesap açmadan misafir olarak oynayabilirsiniz; bilgisayara karşı oyunlarda hiçbir bilginiz telefonunuzdan çıkmaz
• Çevrimiçi masalarda yazışma yoktur; rahatsız eden bir oyuncuyu tek adımda bildirip engelleyebilirsiniz

Çevrimiçi oynamak için Google ile giriş gerekir.

Bir el daha, bir çay daha.
```

### Release notes (max 500)

```text
İlk sürüm. Hoş geldiniz! Bir el daha, bir çay daha.
```

---

## English (en-US)

### App name (max 30)

```text
Bir El Daha: Amerikano Küt
```

### Short description (max 80)

```text
Amerikano (Küt), the Turkish rummy: large cards, clear guidance, no rush.
```

### Full description (max 4000)

```text
Your tea is ready and the cards are on the table: Amerikano (Küt) on your phone and tablet.

Bir El Daha makes the classic Turkish rummy game Amerikano comfortable to play. Every hand has a clear goal: collect the sets (cards of the same rank) and runs (consecutive cards of the same suit) that the hand asks for, lay them on the table, and go out. The lowest score wins.

Comfortable for everyone
• Big, clear cards: three sizes and an optional four-colour deck
• At every step the screen answers “what should I do now?”
• “Hint” and “Tidy Up” when you are stuck
• An “Undo” that takes your turn back to its start
• No rush: there is no clock when you play against the computer
• You always see who did what: cards move across the table, and the last move stands under each player’s name
• Pick up where you left off: the game is saved after every move
• A short practice hand that teaches step by step, plus written rules
• Follows your phone’s text size, with TalkBack labels

Play the way you like
• Against the computer: tables of 3 to 5 players; easy, medium and hard levels
• Short games of 4 hands, medium games of 8 hands or all hands; at the end you can play “One More Hand”
• Random table: play with people you do not know; if nobody comes, computers take the empty seats, so you never wait long
• With friends: create a table, share the code and add 1 to 3 computer players for the remaining seats. Friends with an iPhone can sit at the same table
• Four hand lists: Classic (13 hands), Easy Set (16 hands), Hard Set 1 (14 hands), Hard Set 2 (17 hands)
• The rules you know, such as taking a card out of turn, swapping jokers, going out from the hand and the penalty for not opening; change them if you like

Fair and calm
• Cards are dealt at random every hand, and the computer cannot see your cards
• No ads, no in-app purchases, no betting: the points are only the game’s scores
• Play as a guest without an account; in games against the computer nothing about you leaves your phone
• There is no chat at online tables, and you can report and block a player who bothers you in one step

Playing online needs a Google sign-in.

One more hand, one more tea.
```

### Release notes (max 500)

```text
First release. Welcome! One more hand, one more tea.
```

---

## Not language-specific

### Contact details (public on the store page)

* **Email:** `caanonurr@gmail.com` · **Website:** `https://acanonur.github.io/Amerikano/` · **Phone:** leave empty (optional).
* **Privacy policy:** `https://acanonur.github.io/Amerikano/privacy.html`

### Category and tags

App or game: **Game** · Category: **Card** (not *Casino*) · Tags: *Card*, *Rummy*, *Casual* (pick what the list offers) · **Free**.

### Pictures

See `SCREENSHOTS.md`, “Google Play”. Google also asks for a short description of every picture for people who cannot see it:

| Picture | Türkçe | English |
| --- | --- | --- |
| Feature graphic | Yeşil masa üzerinde beş kart ve Bir El Daha yazısı | Five cards on a green table and the name Bir El Daha |
| `01-table` | Oyun masası: açılmış gruplar, sarı yönlendirme kutusu ve altta oyuncunun kartları | The table with groups of cards, a yellow box that says what to do and the player’s cards below |
| `02-first-turn` | Sıra sizde: desteden çekin ya da yerdeki kartı alın | Your turn: draw from the deck or take the thrown card |
| `03-opening` | Açılış tepsisi: bir küt ve bir seri masaya açılmaya hazır | The opening tray with a set and a run ready for the table |
| `04-question` | Oyun, bir oyuncunun attığı kartı isteyip istemediğinizi soruyor | The game asks whether you want the card another player threw |
| `05-result` | Kazanılan bir elin sonu: herkesin puanı ve sıradaki elin hedefi | The end of a hand you have won: everybody’s points and the goal of the next hand |
| `06-home` | Ana sayfa: Devam Et, Yeni Oyun, Nasıl Oynanır ve Ayarlar düğmeleri | Home with the buttons Continue, New Game, How to Play and Settings |
| `07-random-table` | Rastgele masa: oyuncular aranıyor, oyun birkaç saniye içinde başlıyor | A random table: looking for players, the game starts in a few seconds |
| `08-settings` | Ayarlar: kart boyutu, dört renkli deste ve oyun hızı | Settings: card size, four-colour deck and game speed |
