# Bir El Daha — Amerikano (Küt)

Türk işi rummy oyunu Amerikano (Küt): iPhone, iPad ve Android için. Bilgisayara karşı, tanımadığınız kişilerle rastgele masada ya da
arkadaşlarla oynanır. Ekranlar 60 yaş üstü oyuncular düşünülerek tasarlandı (`docs/DESIGN.md`).

| Klasör | İçerik |
| --- | --- |
| `Packages/AmerikanoCore` | Kural motoru (Swift): kartlar, küt/seri/çift, açma, işleme, joker değişimi, ortadan alma, puanlama, 4 el listesi, bilgisayar oyuncular, ipuçları, açılış tepsisi, online masa kuralları |
| `App/` | iPhone ve iPad uygulaması (SwiftUI). `xcodegen generate` ile `Amerikano.xcodeproj` üretilir |
| `android/core` | Aynı motorun Kotlin karşılığı. İki motor da `Packages/AmerikanoCore/Golden` içindeki kayıtlı oyunları **birebir** oynamak zorundadır |
| `android/app` | Android uygulaması (Jetpack Compose, Android 7 ve üstü) |
| `firestore.rules`, `tests/rules` | Online masaların güvenlik kuralları ve testleri |
| `docs/RELEASE.md` | **İki mağazada yayın rehberi** (hesaplar, Firebase, imzalama, App Store Connect, Google Play). İngilizce |
| `docs/store/` | Mağaza metinleri (TR + EN), anket yanıtları, inceleme notları, ekran görüntüleri, simge |
| `docs/privacy.html`, `terms.html`, `support.html` | Gizlilik, kullanım koşulları ve destek sayfaları (GitHub Pages ile yayınlanır) |

## Geliştirme

### iPhone ve iPad (Mac)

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

### Android (Mac, Windows, Linux)

`android/` klasörünü Android Studio ile açın ya da bir telefon bağlayıp çalıştırın:

```bash
cd android && ./gradlew :app:installDebug
```

Metinler tek yerdedir: `App/Localization/L10n.swift`. Android tablosu ondan üretilir; elle değiştirmeyin:

```bash
python3 Tools/make_android_strings.py
```

## Online kurulum (bir kerelik; 1.0 online ile yayınlanır)

Online oyun için Firebase gerekir; iki uygulama aynı projeyi kullanır, bu yüzden iPhone ve Android oyuncuları aynı masaya oturur.
Ayrıntılı adımlar `docs/RELEASE.md` §4 içinde. Özet:

1. Firebase projesi açın; içine bir iOS (bundle id) ve bir Android uygulaması (`com.amerikano.kut` ve imza parmak izleri) ekleyin.
2. Authentication → Apple ve Google sağlayıcılarını etkinleştirin. Firestore'u açın.
3. Projeyi **Blaze** (kullandıkça öde) planına alın ve bütçe uyarısı kurun: otomatik temizlik (TTL) bunu ister (`docs/RELEASE.md` §4.7–4.8).
4. `firebase deploy --only firestore` ile `firestore.rules` ve otomatik temizlik ayarlarını yayınlayın (kurallar değiştikçe tekrar). Komut satırı olmadan: §4.7.
5. `GoogleService-Info.plist` dosyasını `App/`, `google-services.json` dosyasını `android/app/` altına koyun ve uygulamaları yeniden derleyin: ana ekranda **Online Oyna** düğmesi belirir. İki dosya da git'e girmez.
6. İki gerçek telefonla deneyin, en iyisi bir iPhone ve bir Android (`docs/RELEASE.md` §7).

**Bu dosyalar yoksa geliştirme sırasında uygulamalar yine çalışır:** yalnızca bilgisayara karşı oynanır; giriş düğmeleri ve "Online Oyna" hiç gösterilmez. Ama **mağazaya gidecek yapıda bulunmalıdırlar**: `Tools/preflight.sh --release`, `Tools/preflight_android.py --release` ve yayın iş akışları dosyasız yapıyı reddeder (bilerek çevrimdışı yayın için `ALLOW_OFFLINE_RELEASE=1`).

## Online mimari

Masayı açan kişinin telefonu hakemdir (kuralları işletir, bilgisayar oyuncuları oynatır). Her oyuncuya `rooms/{kod}/views/{uid}` altında kendi elini içeren, rakip ellerini gizleyen görünüm yazılır; hamleler `actions` altına gider. Masalar ve görünümler `expireAt` alanı taşır; Firestore TTL ilkesi bunları kendiliğinden siler.

- **Rastgele masa** (`Room.quick`): "Rastgele Masa Bul" açık bir masaya oturtur ya da 4 kişilik yeni masa açar. Masa 20 sn sonra (biri katılırsa en az 10 sn daha) ya da insanlarla dolunca kendiliğinden başlar; boş yerlere tek bir işlemle bilgisayar oturur.
- **Arkadaşlarla masa:** masa kodu paylaşılır (gelen davet mesajının tamamı da yapıştırılabilir); masayı kuran kaç bilgisayarın oturacağını seçer (toplam 3–5 oyuncu).
- **Giden / uzakta olan oyuncu:** ayrılanın yerine bilgisayar oturur (`Action.leaveTable`); süresi dolan oyuncu için hakem çekişi ve bir atışı oynar, arka arkaya ikinci kez dolarsa koltuk "uzakta" olur ve bilgisayar oynar, oyuncu dokununca geri döner (`Action.imBack`).
- **Hakem:** her 10 sn'de `hostSeenAt` yazar; diğer telefonlar 45 sn haber gelmezse uyarır. Hakem oyundan çıkarsa oyun herkes için biter (sunucu tarafı hakem ayrı bir iştir). Oyun başlamadan ayrılırsa masa sıradaki kişiye devredilir. Hakemin telefonu uyursa (arama, arka plan) geçen süre kimsenin turundan düşmez.
- **Tanımadığınız kişiler:** masada yalnızca ilk adlar görünür, yazışma yoktur, kaba adlar gizlenir (`NameRules`), "Bildir" hem size bildirir hem o kişiyi engeller. Bildirimlere 24 saat içinde bakın (`docs/RELEASE.md` §12).

## Testler ve kontroller

| İş akışı | Ne yapar |
| --- | --- |
| `ci.yml` | Her push: metinler, motor testleri, Firestore kural testleri, simülatör derlemesi, iPhone ve iPad üzerinde oynanan oyun (`UITests`), imzasız Release arşivi, `Tools/preflight.sh` |
| `android.yml` | Motor testleri (kayıtlı oyunlar), sahte telefonlarla online oyunlar, her ekranın beş ekran boyutunda resmi, lint, mağaza paketi, gerçek Android 7 ve 16 üzerinde oynanan oyun, Google Play resimleri |
| `online.yml` | Google'ın yerel Firebase öykünücüsünde, bizim `firestore.rules` ile: iki gerçek Android uygulaması aynı masada oynar, ayrıca bir iPhone uygulaması ile Android uygulamasının online kodu |
| `layout-qa.yml` | iPhone SE, 16e (büyük harflerle de), Air ve iPad'de masa ve online ekranların fotoğrafları |
| `screenshots.yml` | App Store resimleri (isteğe bağlı) |
| `release.yml`, `release-android.yml` | İmzalı mağaza yapıları (elle başlatılır, anahtarlar GitHub Secrets içinde) |

```bash
swift test --package-path Packages/AmerikanoCore      # kural motoru
```

```bash
cd android && ./gradlew :core:test :app:testDebugUnitTest      # Android motoru, ekranları ve resimleri
```

```bash
python3 Tools/check_l10n.py && python3 Tools/check_store_listing.py      # metinler
```

---

## English summary

Bir El Daha is the Turkish rummy game "Amerikano/Küt" for iPhone, iPad (SwiftUI) and Android (Jetpack Compose), designed for older players.
It has an offline engine with computer players of three strengths, and optional online play through Firebase: **random tables** with people
you do not know (computers take the seats nobody fills, so a game always starts) and tables for friends with 1 to 3 computer players.
iPhones and Android phones share the same tables. The engine exists twice, in Swift and in Kotlin; recorded games in
`Packages/AmerikanoCore/Golden` keep both identical. Without the Firebase files the apps are offline-only.
How to release on both stores: **`docs/RELEASE.md`**; store texts and questionnaire answers: `docs/store/`; design: `docs/DESIGN.md`.
Open-source notices: `THIRD_PARTY_NOTICES.md`.
