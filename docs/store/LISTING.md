# App Store listing — Bir El Daha

Every text that App Store Connect asks for, ready to copy and paste (Google Play has its own texts in `PLAY_LISTING.md`). Each block
shows its character limit in the heading; `python3 Tools/check_store_listing.py` (also run in CI) fails if a block is too long, so nothing gets cut off
when you paste it.

* **Primary language:** Turkish. Add English (U.S.) as a second language in App Store Connect → *App Information* →
  *Localizable Information*, then fill both blocks below.
* Wherever you see `{{SOMETHING}}`, replace it with your own value before pasting (see `docs/RELEASE.md`, “Placeholders”).
* The URLs assume the web pages in `docs/` are published with GitHub Pages at `https://acanonur.github.io/Amerikano/`.
  If you host them elsewhere, change the URLs here, in `App/Services/AppLinks.swift` and in App Store Connect.
* Version 1.0 ships **with** online play, so the texts below mention it. Only if you ever upload a build **without** online play
  (no Firebase, `ALLOW_OFFLINE_RELEASE=1`), delete the bullets about random tables, playing with friends and reporting, and the words
  “rastgele masalarda” / “random tables” in the promotional text. Do not promise anything the build you upload cannot do.
* Do not mention Android or Google Play in these texts or pictures: Apple rejects that (Guideline 2.3.10).

---

## Turkish (tr) — primary

### Name (max 30)

```text
Bir El Daha: Amerikano Küt
```

### Subtitle (max 30)

```text
Küt ve seri oyunu — kolayca
```

### Promotional text (max 170) — can be changed at any time without a new review

```text
Çayınızı alın, bir el oynayın. Büyük kartlar, adım adım yönlendirme ve “Geri Al” ile Amerikano artık çok rahat. Bilgisayara karşı, arkadaşlarla ya da rastgele masalarda.
```

### Description (max 4000)

```text
Çayınız hazır, kartlar masada: Amerikano (Küt) oynamanın en rahat hâli.

Bir El Daha, bilinen Amerikano kâğıt oyununu telefonunuza ve tabletinize getirir. Her elin hedefi belli: o elin istediği küt (aynı sayıdan kartlar) ve serileri (aynı işaretten ardışık kartlar) toplayın, masaya açın, elinizi bitirin. En düşük puan kazanır.

HERKES İÇİN RAHAT
• Büyük, net kartlar: üç boyut ve dört renkli deste seçeneği
• Her adımda ekranda “şimdi ne yapmalıyım?” sorusunun cevabı
• Takıldığınızda “İpucu” ve “Otomatik Diz”
• Turunuzu başa alan “Geri Al”
• Acele yok: bilgisayara karşı oynarken saat işlemez
• Kim ne attı, hep görünür: kartlar masada hareket eder, son hamle oyuncunun adının altında yazar
• Kaldığınız yerden devam: oyun her hamlede kaydedilir
• Küçük bir deneme eliyle adım adım öğreten rehber ve yazılı kurallar
• Telefonunuzun yazı boyutuna uyum ve VoiceOver etiketleri

NASIL OYNAMAK İSTERSENİZ
• Bilgisayara karşı: 3 ila 5 kişilik masa; kolay, orta ve zor seviyeler
• Kısa oyun 4 el, orta oyun 8 el, uzun oyun bütün eller; sonunda “Bir El Daha” diyebilirsiniz
• Rastgele masa: tanımadığınız oyuncularla oynayın; kimse gelmezse yerlere bilgisayar oturur, uzun beklemezsiniz (Apple ya da Google ile giriş gerekir)
• Arkadaşlarla: masa kurun, kodu paylaşın; kalan yerlere 1 ila 3 bilgisayar oyuncu ekleyin (Apple ya da Google ile giriş gerekir)
• Dört farklı el listesi: Klasik (13 el), Kolay Set (16 el), Zor Set 1 (14 el), Zor Set 2 (17 el)
• Ortadan alma, joker değişimi, arabitiş ve açamama cezası gibi bildiğiniz kurallar; isterseniz değiştirin

ADİL VE SAKİN
• Kartlar her elde rastgele dağıtılır, bilgisayar sizin kartlarınızı görmez
• Reklam yok, uygulama içi satın alma yok, bahis yok: puanlar yalnızca oyunun puanlarıdır
• Hesap açmadan misafir olarak oynayabilirsiniz; bilgisayara karşı oyunlarda hiçbir bilginiz telefonunuzdan çıkmaz
• Çevrimiçi masalarda yazışma yoktur; rahatsız eden bir oyuncuyu tek adımda bildirip engelleyebilirsiniz
• iPhone ve iPad için

Bir el daha, bir çay daha.
```

### Keywords (max 100) — comma-separated, no spaces after the commas

```text
iskambil,kağıt oyunu,kart oyunu,rummy,masa oyunu,arkadaşlarla,çevrimiçi,zeka,büyük kartlar,klasik
```

### What’s New in this version (max 4000)

```text
İlk sürüm. Hoş geldiniz! Bir el daha, bir çay daha.
```

### Support URL

```text
https://acanonur.github.io/Amerikano/support.html
```

### Marketing URL (optional)

```text
https://acanonur.github.io/Amerikano/
```

### Privacy Policy URL

```text
https://acanonur.github.io/Amerikano/privacy.html
```

---

## English (U.S.) — secondary

### Name (max 30)

```text
Bir El Daha: Amerikano Küt
```

### Subtitle (max 30)

```text
Amerikano Küt card game
```

### Promotional text (max 170) — can be changed at any time without a new review

```text
Grab your tea and play a hand. Large cards, step-by-step guidance and an always-visible Undo make Amerikano relaxed and easy. Play the computer, friends or random tables.
```

### Description (max 4000)

```text
Your tea is ready and the cards are on the table: the most comfortable way to play Amerikano (Küt).

Bir El Daha brings the classic Turkish rummy game Amerikano to your phone and tablet. Every hand has a clear goal: collect the sets (cards of the same rank) and runs (consecutive cards of the same suit) that the hand asks for, lay them on the table, and go out. The lowest score wins.

COMFORTABLE FOR EVERYONE
• Big, clear cards: three sizes and an optional four-colour deck
• At every step the screen answers “what should I do now?”
• “Hint” and “Tidy Up” when you are stuck
• An “Undo” that takes your turn back to its start
• No rush: there is no clock when you play against the computer
• You always see who did what: cards move across the table, and the last move stands under each player’s name
• Pick up where you left off: the game is saved after every move
• A short practice hand that teaches step by step, plus written rules
• Follows your phone’s text size, with VoiceOver labels

PLAY THE WAY YOU LIKE
• Against the computer: tables of 3 to 5 players; easy, medium and hard levels
• Short games of 4 hands, medium games of 8 hands or all hands; at the end you can play “One More Hand”
• Random table: play with people you do not know; if nobody comes, computers take the empty seats, so you never wait long (Apple or Google sign-in required)
• With friends: create a table, share the code; add 1 to 3 computer players for the remaining seats (Apple or Google sign-in required)
• Four hand lists: Classic (13 hands), Easy Set (16 hands), Hard Set 1 (14 hands), Hard Set 2 (17 hands)
• The rules you know, such as taking a card out of turn, swapping jokers, going out from the hand and the penalty for not opening; change them if you like

FAIR AND CALM
• Cards are dealt at random every hand, and the computer cannot see your cards
• No ads, no in-app purchases, no betting: the points are only the game’s scores
• Play as a guest without an account; in games against the computer nothing about you leaves your phone
• There is no chat at online tables, and you can report and block a player who bothers you in one step
• For iPhone and iPad

One more hand, one more tea.
```

### Keywords (max 100) — comma-separated, no spaces after the commas

```text
rummy,card game,turkish,melds,sets,runs,friends,online,offline,large cards,easy,family,classic,brain
```

### What’s New in this version (max 4000)

```text
First release. Welcome! One more hand, one more tea.
```

### Support URL

```text
https://acanonur.github.io/Amerikano/support.html
```

### Marketing URL (optional)

```text
https://acanonur.github.io/Amerikano/
```

### Privacy Policy URL

```text
https://acanonur.github.io/Amerikano/privacy.html
```

---

## Not language-specific

### Copyright (max 100)

```text
2026 {{DEVELOPER_NAME}}
```

### Category

* **Primary:** Games → subcategory **Card**; second subcategory **Board** (do **not** pick “Casino”).
* **Secondary category:** leave empty.

### Price

Free. No in-app purchases.

### TestFlight: What to Test — Turkish (max 4000)

Paste into App Store Connect → TestFlight → the build → *Test Information* (only needed for external testers; internal testers
do not need it).

```text
Merhaba! Bu sürümde şunlara bakmanızı rica ederiz:
1. “Misafir olarak oyna” ile girin, Yeni Oyun’u başlatın. İlk oyunda kısa anlatımı izleyin, sonra birkaç el oynayın. İpucu ve Geri Al’ı deneyin.
2. Oyundan çıkıp Ana Sayfa’daki “Devam Et” ile kaldığınız yerden devam edin.
3. Ayarlar’dan kart boyutunu ve dili değiştirin.
4. Apple ya da Google ile giriş yaptıysanız: Online Oyna > Rastgele Masa Bul. Yaklaşık 20 saniye sonra boş yerlere bilgisayarlar oturur ve oyun başlar.
5. Online Oyna > Arkadaşlarla Masa Kur: bilgisayar sayısını seçin, ikinci bir telefondan masaya kodla katılın ve bir el oynayın. Katılan oyuncu menüden çıkınca yerine bilgisayarın oturduğunu görün.
Takıldığınız, yanlış gördüğünüz ya da okumakta zorlandığınız her şeyi bize iletin (TestFlight’tan ekran görüntüsüyle paylaşabilirsiniz).
```

### TestFlight: What to Test — English (max 4000)

```text
Hello! In this build please check:
1. Choose “Play as guest” and start a New Game. Follow the short lesson before the first game, then play a few hands and try Hint and Undo.
2. Leave the game and pick it up again with “Continue” on the home screen.
3. Change the card size and the language in Settings.
4. If you signed in with Apple or Google: Play Online > Find a Random Table. After about 20 seconds computers take the empty seats and the game starts.
5. Play Online > Create a Table for Friends: choose the number of computers, join from a second phone with the code and play a hand. Leave the table from the menu on that phone and watch a computer take its seat.
Tell us about anything that got stuck, looked wrong or was hard to read (you can send a screenshot from TestFlight).
```

### Screenshots

See `docs/store/SCREENSHOTS.md`.

### Review notes

See `docs/store/REVIEW_NOTES.md`.

### Age rating, privacy answers, export compliance, EU trader status

See `docs/store/CONNECT_ANSWERS.md`.
