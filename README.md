# Amerikano (Küt) — iOS

- `Packages/AmerikanoCore`: kural motoru (kartlar, küt/seri/çift doğrulama, işleme, joker değişimi, ortadan alma, puanlama, 4 el listesi), botlar. `swift test` ile test edilir.
- `App/`: SwiftUI uygulaması. `xcodegen generate` ile `Amerikano.xcodeproj` üretilir.

## Online kurulum (bir kerelik)
1. Firebase projesi aç, iOS uygulaması ekle (bundle id: `com.amerikano.kut` veya kendi id'n; `project.yml`'i güncelle).
2. Authentication → Apple ve Google sağlayıcılarını etkinleştir. Firestore'u aç ve `firestore.rules` dosyasını yayınla.
3. `GoogleService-Info.plist` dosyasını `App/` altına koy; `project.yml` içindeki `GOOGLE_CLIENT_ID` ve `GOOGLE_REVERSED_CLIENT_ID` değerlerini plist'tekilerle değiştir.
4. Xcode'da Signing'e takımını ekle (Sign in with Apple yeteneği entitlements'ta hazır).

Plist yoksa uygulama çalışır; misafir olarak botlarla oynanır, online kapalıdır.

## Online mimari
Oda sahibinin cihazı hakemdir (kuralları işletir, botları oynatır). Her oyuncuya `rooms/{kod}/views/{uid}` altında kendi elini içeren, rakip ellerini gizleyen görünüm yazılır; hamleler `actions` altına gider. Ev sahibi oyundan çıkarsa oyun durur; süresi dolan oyuncunun turunu bot oynar.
