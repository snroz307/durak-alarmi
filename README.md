# İnecekVar — akıllı yolcu bilgilendirme uygulaması

Flutter ile yazılmış mobil uygulama. Dört bölümü var:

- **Alarm:** Hattı ve ineceğin durağı seç. Telefon kilitliyken bile durağa yaklaşınca alarm çalar.
- **Bekle:** Duraktayken beklediğin otobüsü seç; ATUS'taki kalan süre seçtiğin dakikaya inince alarm çalar.
- **Yoğunluk:** 2025 Konyakart binişlerinden hesaplanan saatlik tahmini yoğunluk.
- **Topluluk:** Anlık paylaşımlar ("110 bugün çok dolu"), soru-cevap ("Otogara nasıl gidilir?"), hat puanları ve yolcuların doluluk bildirimleri. Ortak sunucu: Supabase.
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

## ATUS canlı verisi hakkında

"Bekle" bölümü, ATUS sitesinin "Otobüsüm Nerede?" sayfasının kullandığı isteği (`otobusum-nerede-liste-getir`) okur.
Bu, belgelenmiş resmî bir API değildir; okul projesi ve kişisel deneme içindir. Uygulama herkese açılacaksa
Konya Büyükşehir Belediyesi'nden izin ya da resmî veri erişimi alınmalıdır. Site değişirse bu bölüm çalışmayı bırakabilir.

## Topluluk sunucusu (Supabase) — bir kerelik kurulum

1. https://supabase.com adresinde ücretsiz hesap aç → **New project**. Ad: `durak-alarmi`, bölge: **Frankfurt (eu-central-1)**, bir veritabanı şifresi belirle (bir yere not et).
2. Proje açılınca sol menüden **SQL Editor → New query**. `kurulum/supabase.sql` dosyasının tamamını yapıştır ve **Run**'a bas. "Success" görmelisin.
3. **Project Settings → API** (ya da **Data API**) sayfasından iki bilgiyi kopyala: **Project URL** ve **anon public** anahtarı.
4. `lib/sunucu_ayar.dart` dosyasında iki tırnağın arasına yapıştır:
   ```dart
   const supabaseUrl = 'https://xxxx.supabase.co';
   const supabaseAnonKey = 'eyJ...';
   ```
   **service_role** anahtarını asla uygulamaya koyma.
5. Uygulamayı yeniden derle.

Gizlilik: Gönderilerde ad-soyad, telefon, konum tutulmaz; yalnızca takma ad ve rastgele bir kurulum kimliği. Uygulama bağlantı ve telefon numarası paylaşımını engeller; 3 şikâyet alan gönderi gizlenir. Herkese açık yayında ayrıca KVKK aydınlatma metni ve gönderileri denetleyen biri gerekir.

## Sürüm 1.2 — hesaplar, doğrulama, canlı harita, 81 il

### Supabase kurulumu (bir kez)
1. **SQL Editor → New query**: `kurulum/supabase_v2.sql` dosyasının tamamını yapıştır → **Run**.
2. **Authentication → Sign In / Providers → Email**: "Confirm email" açık olsun.
3. **Authentication → Emails → Confirm signup** ve **Reset password** şablonlarına `{{ .Token }}` ekle
   (uygulama e-postadaki kodu ister).
4. **Edge Functions → Deploy a new function → Via Editor**: adı `inecekvar`, içeriği
   `supabase/functions/inecekvar/index.ts` → **Deploy**. Ayarlarında **Verify JWT** kapalı olsun
   (işlev oturumu kendisi doğrular).
5. İsteğe bağlı: **Edge Functions → Secrets** → `ANTHROPIC_API_KEY` (yapay zekâ denetimi). Yoksa yalnızca
   kural denetimi çalışır.

### Güvenlik özeti
- Yazma işlemlerinin hepsi sunucu işlevinden geçer: giriş + e-posta doğrulaması + hız sınırı + kural ve yapay zekâ denetimi.
- Doluluk bildiriminde konum yalnızca "güzergâha 300 m yakın mı" kontrolü için kullanılır, kaydedilmez.
- Canlı paylaşım: kimlik gösterilmez, ~11 m'ye yuvarlanır, 2 dk sonra görünmez, 5 dk sonra silinir, en fazla 90 dk.
- RLS + sütun izinleri: kimin yazdığını gösteren alanlar dışarıya kapalı. Gizli anahtarlar uygulamada değil, sunucuda.
- Oturum anahtarları telefonun güvenli kasasında. Hesap silinince bütün veriler silinir.
- `lib/ekranlar/kvkk.dart` içindeki veri sorumlusu adı ve e-postasını yayınlamadan önce kendi bilgilerinle değiştir.
