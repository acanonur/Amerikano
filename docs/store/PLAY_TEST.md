# Google Play: the test with 12 people

A new personal account may only publish after a **closed test with at least 12 people who stay in it for 14 days without a break**
([Google's rule](https://support.google.com/googleplay/android-developer/answer/14151465)). Then you fill in a form about the test, and
Google answers usually within seven days. This page has the message for the testers and the answers for that form. How to set the test up
in Play Console: `docs/RELEASE.md` §9.3.

* Invite 15 or more. If one of exactly 12 leaves, the 14 days start again.
* A name on your list is not enough: each person has to open the link, become a tester and install the game.
* The testers belong only into the **closed** test. Who has joined the *internal* test
  [cannot take part in the closed one](https://support.google.com/googleplay/android-developer/answer/9845334).
* Google also looks at whether people really played, and may ask for more days if they did not. Remind them once in the middle.

## 1. The message for the testers

Put the link from Play Console (*Closed testing* → *Testers* → *Copy link*) in place of `{{TEST_LINK}}`.

```text
Merhaba! Amerikano (Küt) oyunu “Bir El Daha” Android telefonlar için hazır. Google Play’de yayımlanmadan önce denemenizi rica ediyorum.

1. Bana verdiğiniz Gmail adresi telefonunuzda açık olsun. Şu bağlantıya dokunun ve açılan sayfada teste katılın:
{{TEST_LINK}}
2. Aynı sayfadaki bağlantıyla oyunu Google Play’den yükleyin.
3. Oyun en az 14 gün telefonunuzda kalsın, testten çıkmayın.
4. Arada bir el oynayın: bilgisayara karşı, rastgele masada, arkadaşlarla.

Takıldığınız, okumakta zorlandığınız ya da beğendiğiniz ne varsa bana yazın. Çok teşekkür ederim!
```

```text
Hello! The card game “Bir El Daha” (Amerikano) is ready for Android phones. Before it goes public on Google Play I would like you to try it.

1. Use the Gmail address you gave me on your phone. Tap this link and join the test on the page that opens:
{{TEST_LINK}}
2. Install the game from Google Play with the link on the same page.
3. Please keep it on your phone for at least 14 days and do not leave the test.
4. Play a hand now and then: against the computer, at a random table, with friends.

Tell me about anything that got stuck, was hard to read or that you liked. Thank you very much!
```

## 2. What to ask them after a week

Write the answers down: Google asks what people said, how you collected it, and what you changed.

```text
1. Oyunu rahatça açıp ilk elinizi oynayabildiniz mi?
2. Takıldığınız bir yer oldu mu? Nerede?
3. Kartlar ve yazılar rahat okunuyor mu?
4. Rastgele masada ya da arkadaşlarınızla oynadınız mı? Nasıl gitti?
5. Neyi değiştirmemizi istersiniz?
```

```text
1. Could you open the game and play your first hand without help?
2. Did you get stuck anywhere? Where?
3. Are the cards and the words easy to read?
4. Did you play at a random table or with friends? How did it go?
5. What should we change?
```

## 3. The form after the 14 days

Play Console → *Dashboard* → **Apply for production**. It has three parts. What is known today is written out; what only the test can tell
is in brackets. **Write there what really happened.**

### About your closed test

* *How easy was it to recruit testers?* → choose what was true.
* *Did the testers use all features, and did they play like later players will?*

  ```text
  The testers are [family members and friends, most of them over 55], the people this game is made for. They played against the computer, at random tables and at tables with friends, on [number] different phones. [What some of them did not use, and why.] Later players will probably play more often against strangers than the testers did.
  ```
* *What did they say, and how did you collect it?*

  ```text
  I asked every tester the same five questions by [WhatsApp / phone] after a week and wrote the answers down. [The three things that were said most often.]
  ```

### About your game

* *Target audience:*

  ```text
  Adults, above all people over 55 who know the Turkish card game Amerikano (also called Küt) from playing at home with family and friends. They live in Türkiye or belong to Turkish families abroad. The game is in Turkish and English. It is not made for children.
  ```
* *What makes the game unique?*

  ```text
  It is made for older players. Cards and letters are large, one sentence on the screen always says what to do next, a turn can be taken back, and there is no clock against the computer. There are no ads, no purchases and no betting. At online tables computers take the empty seats, so nobody waits long, and people with an Android phone and people with an iPhone play at the same table.
  ```
* *Expected installs in the first year:* choose the lowest range you believe in. It has no influence on the answer that we know of.

### Is it ready for everybody?

* *What did you change because of the test?*

  ```text
  [For example: “Two testers could not find ..., so the button is now ...” and the number of the version with the change.]
  ```
* *How did you decide that it is ready?*

  ```text
  All testers could finish their games, and what they reported is fixed. [Only if it is true.] Every change is also checked automatically: the rules are compared with recorded games, scripts play whole hands on Android 7 and Android 16, two phones play with each other online, and every screen is photographed on five sizes to find text that does not fit.
  ```
