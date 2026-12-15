# Durak Alarmı — Konya akıllı yolcu bilgilendirme uygulaması

Flutter ile yazılmış mobil uygulama. Dört bölümü var:

- **Alarm:** Hattı ve ineceğin durağı seç. Telefon kilitliyken bile durağa yaklaşınca alarm çalar.
- **Yoğunluk:** 2025 Konyakart binişlerinden hesaplanan saatlik tahmini yoğunluk.
- **Yorumlar:** Hatlara puan ve yorum.
- **Arıza:** Fotoğraflı arıza bildirimi ve takip kodu.

Veriler `assets/` klasöründe, uygulamanın içinde: 181 hat ve 4.488 durak (ATUS, 13.12.2026) ile 2025 Konyakart binişleri (Konya Büyükşehir Belediyesi Açık Veri Portalı). İnternet olmadan da alarm kurulabilir.

## Kurulum (bir kerelik)

1. Flutter'ı kur: https://docs.flutter.dev/get-started/install
   Android için Android Studio da gerekir. Kurulumu `flutter doctor` ile kontrol et.
2. Bu klasörde bir terminal aç ve sırayla şunları çalıştır:

```
flutter create --org com.ornek --project-name durak_alarmi --platforms android,ios .
dart run kurulum/kur.dart
flutter pub get
```

`flutter create` eksik platform klasörlerini (android/, ios/) oluşturur, mevcut `lib/` dosyalarına dokunmaz.
`kur.dart` ise konum, arka plan ve bildirim izinlerini ayar dosyalarına ekler.

3. Telefonu USB ile bağla (Android'de *Geliştirici seçenekleri → USB hata ayıklama* açık olmalı) ve çalıştır:

```
flutter run
```

APK almak için: `flutter build apk --release`. Dosya `build/app/outputs/flutter-apk/` klasörüne çıkar.

## Ekran kapalıyken nasıl çalışıyor?

- **Android:** Alarm kurulunca konum, kalıcı bir bildirimle ("Durak alarmı açık") çalışan **ön plan servisiyle** izlenir. Ekran kilitlenince ya da başka uygulamaya geçince takip sürer. Durağa yaklaşınca, kilit ekranında da görünen ve **sen kapatana kadar çalan** bir alarm bildirimi gelir (sistemin alarm sesiyle).
- **iOS:** *Background Modes → Location updates* açık olduğu için takip arka planda sürer. Alarm, "zamana duyarlı" bir bildirimle gelir. iOS'ta ses bir kez çalar, tekrar etmez.

**Sınırlar:**
- Uygulamayı son uygulamalar ekranından **kaydırıp tamamen kapatırsan** takip durur. Ekranı kilitlemek sorun değil.
- Bazı Android telefonlar (Xiaomi, Huawei, Oppo vb.) pil tasarrufu için arka plan uygulamalarını kapatır. Ayarlar → Pil → bu uygulama için **"Kısıtlama yok"** seçilmeli.
- Telefon sessizdeyse Android'de alarm sesi yine de çalar, çünkü alarm ses kanalını kullanıyor. iOS'ta sessiz modda yalnızca titreşim olur.

## Sonraki adımlar (proje raporu için öneriler)

- Yorum ve arıza bildirimlerini **Firebase Firestore**'a taşımak (şu an telefonda saklanıyor).
- Yolcuların "dolu/boş" bildirmesiyle **topluluk kaynaklı doluluk** göstergesi.
- Belediyeden izin alınırsa ATUS'un canlı araç konumuyla "otobüs durağa 1 durak kala" alarmı.
- Harita için `flutter_map` paketi.
