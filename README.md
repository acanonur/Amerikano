# Bir El Daha — Amerikano (Küt) · iOS

- `Packages/AmerikanoCore`: kural motoru (kartlar, küt/seri/çift doğrulama, işleme, joker değişimi, ortadan alma, puanlama, 4 el listesi), botlar. `swift test` ile test edilir.
- `App/`: SwiftUI uygulaması. `xcodegen generate` ile `Amerikano.xcodeproj` üretilir.
- `docs/RELEASE.md`: **App Store'a yayın rehberi** (hesaplar, Firebase, derleme, App Store Connect, inceleme). İngilizce yazılmıştır.
- `docs/store/`: mağaza metinleri (TR + EN), yaş derecelendirmesi/gizlilik yanıtları, inceleme notları, ekran görüntüleri.
- `docs/privacy.html`, `docs/support.html`: gizlilik politikası ve destek sayfaları (GitHub Pages ile yayınlanır).

## Geliştirme (Mac)

```bash
brew install xcodegen
xcodegen generate
open Amerikano.xcodeproj
```

Kişisel ayarlar (takım kimliği, bundle id, Google kimlikleri) `Config/Local.xcconfig` dosyasına yazılır; git bu dosyayı yok sayar:

```text
DEVELOPMENT_TEAM = ABCDE12345
PRODUCT_BUNDLE_IDENTIFIER = com.yourname.birelDaha      # yalnızca varsayılanı (com.amerikano.kut) kullanmıyorsanız
GOOGLE_CLIENT_ID = ...                                  # GoogleService-Info.plist içindeki CLIENT_ID
GOOGLE_REVERSED_CLIENT_ID = ...                         # aynı dosyadaki REVERSED_CLIENT_ID
```

## Online kurulum (bir kerelik; 1.0 online ile yayınlanır)

Online oyun için Firebase gerekir; ayrıntılı adımlar `docs/RELEASE.md` içinde (bölüm 4). Özet:

1. Firebase projesi aç, iOS uygulaması ekle (bundle id yukarıdakiyle aynı olmalı).
2. Authentication → Apple ve Google sağlayıcılarını etkinleştir. Firestore'u aç.
3. `firebase deploy --only firestore` ile `firestore.rules` ve otomatik temizlik (TTL) ayarlarını yayınla (kurallar değiştikçe tekrar).
4. `GoogleService-Info.plist` dosyasını `App/` altına koy ve uygulamayı yeniden derle: ana ekranda **Online Oyna** düğmesi belirir.
5. Herkese açmadan önce projeyi **Blaze** (kullandıkça öde) planına al ve bütçe uyarısı kur: rastgele masalar tanımadığınız kişileri getirir, kullanım sizin denetiminizde değildir (bir oyun yaklaşık bir kuruş eder; ayrıntı `docs/RELEASE.md` §4.6).
6. İki gerçek telefonla dene (`docs/RELEASE.md` §6): rastgele masa, masadan ayrılma, ev sahibinin ekranını kilitleme.

**`GoogleService-Info.plist` yoksa geliştirme sırasında uygulama yine çalışır:** yalnızca bilgisayara karşı (misafir) oynanır; Apple/Google girişi ve "Online Oyna" (rastgele masa, arkadaşlarla oda) hiç gösterilmez. Ama **App Store'a gidecek yapıda dosya bulunmalıdır**: 1.0 online ile yayınlanır, bu yüzden `Tools/preflight.sh --release` ve `release.yml` dosyasız yapıyı reddeder (bilerek çevrimdışı yayın için `ALLOW_OFFLINE_RELEASE=1`).

## Online mimari

Masayı açan kişinin cihazı hakemdir (kuralları işletir, bilgisayar oyuncuları oynatır). Her oyuncuya `rooms/{kod}/views/{uid}` altında kendi elini içeren, rakip ellerini gizleyen görünüm yazılır; hamleler `actions` altına gider. Odalar ve görünümler `expireAt` alanı taşır; Firestore TTL ilkesi bunları kendiliğinden siler.

- **Rastgele masa** (`Room.quick`): "Rastgele Masa Bul" açık bir masaya oturtur ya da 4 kişilik yeni masa açar. Masa 20 sn sonra (biri katılırsa en az 10 sn daha) ya da insanlarla dolunca kendiliğinden başlar; boş yerlere tek bir işlemle bilgisayar oturur (`RoomService.beginPlaying`). Kural parçaları `AmerikanoCore/Online.swift` içinde ve `swift test` ile sınanır.
- **Arkadaşlarla masa:** oda kodu paylaşılır; ev sahibi lobide kaç bilgisayarın oturacağını seçer (toplam 3–5 oyuncu).
- **Giden / uzakta olan oyuncu:** masadan ayrılanın yerine bilgisayar oturur (`Action.leaveTable`); süresi dolan oyuncu için ev sahibi çekişi ve bir atışı oynar (açma yok), arka arkaya ikinci kez dolarsa koltuk "uzakta" olur ve bilgisayar oynar, oyuncu dokununca geri döner (`Action.imBack`).
- **Ev sahibi:** her 10 sn'de `hostSeenAt` yazar; diğer cihazlar 45 sn haber gelmezse uyarır. Ev sahibi oyundan çıkarsa oyun herkes için biter (sunucu tarafı hakem ayrı bir iştir). Lobide ev sahibi ayrılırsa masa sıradaki kişiye devredilir.

## Testler ve kontroller

GitHub Actions (`.github/workflows/ci.yml`) her push'ta çalışır: metin (TR/EN) kontrolü, motor testleri, Firestore kural testleri (emülatör), simülatör derlemesi, imzasız Release arşivi ve `Tools/preflight.sh`.
Masa kodu değişince `layout-qa.yml` oyun masasını üç iPhone boyutunda fotoğraflar; `screenshots.yml` App Store ekran görüntülerini simülatörden üretir (isteğe bağlı).

```bash
cd Packages/AmerikanoCore && swift test       # kural motoru
python3 Tools/check_l10n.py                   # TR/EN metinleri eksiksiz mi
python3 Tools/check_store_listing.py          # mağaza metinleri karakter sınırlarında mı
```

---

## English summary

Bir El Daha is a SwiftUI game (Turkish rummy "Amerikano/Küt") for iPhone and iPad with an offline engine, computer players and optional
online play through Firebase (Apple/Google sign-in, Firestore): **random tables** with people you do not know (computers take the seats
nobody fills, so a game always starts), and tables for friends with 1 to 3 computer players. A player who leaves or goes away is replaced
by a computer. Without `GoogleService-Info.plist` the app is offline-only.
Release steps for the App Store are in **`docs/RELEASE.md`**; store texts and questionnaire answers are in `docs/store/`.
Open-source notices: `THIRD_PARTY_NOTICES.md`.
