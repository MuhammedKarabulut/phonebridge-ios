# Köprü Alıcı — iOS (SwiftUI)

Android alıcının iOS karşılığı: aynı tel protokolü (TCP + AES-256-GCM, PIN'den
PBKDF2), aynı mesajlar, aynı özellikler — arama ekranı, ses köprüsü, SMS, rehber,
ses kaydırıcıları.

> **Neden burada derlenmiyor:** iOS uygulaması yalnızca macOS + Xcode ile derlenir.
> Bu proje Windows'ta yazıldığı için **GitHub Actions'ın macOS runner'ında** derlenir.

## 1) Depoyu hazırla

GitHub'da yeni bir repo aç (public olması ücretsiz Actions dakikaları için en rahatı).
Bu klasörün içeriğini repo köküne yükle:

```
ios/                          ← bu proje
.github/workflows/ios.yml     ← derleme akışı
```

Windows'ta hızlı yol: GitHub web arayüzünde **Add file → Upload files** ile
`ios` klasörünü ve `.github` klasörünü sürükle-bırak.

## 2) IPA'yı üret

Repo → **Actions** → **iOS build** → **Run workflow**.
2-3 dakika sonra **Artifacts → PhoneBridge-ipa** → indir, aç (içinde `PhoneBridge.ipa`).

Derleme patlarsa: log'daki `error:` satırlarını bana gönder, düzeltirim
(ilk Swift derlemesinde küçük hatalar çıkması normal — burada derleyemedim).

## 3) iPhone'a kur (Windows)

1. [Sideloadly](https://sideloadly.io/) kur.
2. iPhone'u USB ile bağla, cihazı seç.
3. `PhoneBridge.ipa` dosyasını sürükle, **Apple ID**'ni gir.
4. **Start** → cihazda "Geliştiriciyi güven" (Ayarlar → Genel → VPN ve Cihaz Yönetimi).

Ücretsiz Apple ID ile imza **7 gün** geçerlidir; süre dolunca Sideloadly'de
yeniden imzalarsın (veriler korunur). Ücretli geliştirici hesabında 1 yıl.

## 4) Kullanım

1. iPhone ile pasif telefon **aynı Wi-Fi'da** olmalı (veya hotspot).
2. iPhone'da **Yerel Ağ** iznini ver (ilk bağlantıda sorar) — vermezsen bağlanamaz.
3. Köprü Alıcı'yı aç: **Sunucu IP** (pasif telefondaki Köprü Verici ekranında yazar)
   ve **6 haneli PIN** → **Bağlan**.
4. Rehber iznini ver (kişiler iPhone'dan okunur).
5. Gelen arama → tam ekran ekran → **Cevapla**. Ses otomatik olarak iPhone'a alınır;
   "Ses: bu telefondan" yazısına dokunarak geri verebilirsin.
6. **Aramalar** sekmesinin sağ altındaki yeşil **tuş takımı** ile numara çevir; arama
   ekranı hemen açılır (Aranıyor → Aramada).
7. Görüşme sırasında telefonu kulağına götürünce **ekran kararır ve dokunuşlar kilitlenir**
   (`UIDevice.proximityMonitoring`), uzaklaştırınca geri açılır.
8. **Ayarlar → Ses seviyesi** kaydırıcıları konuşma sırasında anında etkili.

## Notlar / sınırlar

- Protokol Android ile **birebir aynı**; iki alıcı (Android + iOS) aynı anda bağlanamaz,
  tek oturum vardır.
- iOS'ta soket, arka planda yalnızca ses oturumu açıkken yaşar. Uygulama arka plana
  geçerken ses oturumunu ayakta tutmaya çalışır; iOS yine de askıya alırsa arama
  sırasında uygulamayı ön planda tut.
- iOS, çağrı sesini **yakalayamaz**; ses her zaman pasif telefondan köprüyle gelir
  (Android ile aynı mimari).
- `com.phonebridge.receiver.ios` paket kimliğini kendi Apple ID'ne göre değiştirmen
  gerekmez; Sideloadly imzalarken otomatik eşler.
