import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vibration/vibration.dart';

import 'bekleme.dart';
import 'veri.dart';

/// Bildirimdeki "Uyandım" düğmesine uygulama kapalıyken basılırsa çağrılır.
/// Bildirimi kapatmak yeterli olduğu için burada ek iş yapılmıyor.
@pragma('vm:entry-point')
void arkaPlanBildirim(NotificationResponse r) {}

/// Alarm nasıl uyarsın: ses + titreşim, yalnız titreşim, yalnız ses.
enum UyariTuru { sesVeTitresim, titresim, ses }

extension UyariTuruAd on UyariTuru {
  String get ad => const ['Sesli ve titreşimli', 'Yalnız titreşim', 'Yalnız ses'][index];
  bool get sesli => this != UyariTuru.titresim;
  bool get titresimli => this != UyariTuru.ses;
}

class AlarmDurum {
  final Hat hat;
  final Durak hedef;
  final double esik; // alarmın çalacağı mesafe (m)
  final double? kalan; // hedefe kalan kuş uçuşu mesafe (m)
  final double? dogruluk; // GPS doğruluğu (m)
  final bool caldi;
  final UyariTuru tur;
  const AlarmDurum(this.hat, this.hedef, this.esik,
      {this.kalan, this.dogruluk, this.caldi = false, this.tur = UyariTuru.sesVeTitresim});

  AlarmDurum yeni({double? kalan, double? dogruluk, bool? caldi}) => AlarmDurum(
      hat, hedef, esik,
      kalan: kalan ?? this.kalan,
      dogruluk: dogruluk ?? this.dogruluk,
      caldi: caldi ?? this.caldi,
      tur: tur);
}

/// Durak alarmı: konumu arka planda izler, durağa yaklaşınca alarm bildirimi çalar.
///
/// Android: konum, kalıcı bir bildirimle çalışan ön plan servisiyle izlenir; ekran
/// kilitliyken ve uygulama arka plandayken devam eder.
/// iOS: "Background Modes → Location updates" açık olduğu sürece arka planda devam eder.
class Alarm {
  static final bildirim = FlutterLocalNotificationsPlugin();
  static final durum = ValueNotifier<AlarmDurum?>(null);
  static StreamSubscription<Position>? _abone;
  static final _oynatici = AudioPlayer();
  static Timer? _titret;
  /// Alarm şu an çalıyor mu (ses/titreşim döngüsü)
  static final caliyor = ValueNotifier<bool>(false);
  /// Ses çalınamazsa sebebi (ekranda gösterilir; sorunu bulmayı kolaylaştırır)
  static final sesHatasi = ValueNotifier<String?>(null);
  static double? _eskiSes; // alarmdan önceki ses düzeyi (alarm bitince geri konur)
  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// Sesin çalacağı ortam: iPhone'da sessiz moda rağmen çalar, Android'de "alarm" ses kanalını kullanır.
  static final _sesOrtami = AudioContext(
    iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    android: AudioContextAndroid(
      isSpeakerphoneOn: true,
      stayAwake: true,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.alarm,
      audioFocus: AndroidAudioFocus.gainTransientExclusive,
    ),
  );

  static final _titresim = Int64List.fromList([0, 900, 400, 900, 400, 900]);

  static const _alarmKanal = 'durak_alarmi_v2';
  static const _titresimKanal = 'durak_alarmi_titresim';
  static const _yolKanal = 'yolculuk';
  static const _alarmId = 1;
  static const _yolId = 2;

  static Future<void> baslat() async {
    await bildirim.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.actionId == 'uyandim') uyandim();
      },
      onDidReceiveBackgroundNotificationResponse: arkaPlanBildirim,
    );

    final android = bildirim.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(AndroidNotificationChannel(
      _alarmKanal,
      'Durak alarmı',
      description: 'İneceğin durağa yaklaşınca çalan alarm',
      importance: Importance.max,
      playSound: false, // alarm sesi uygulamanın kendi oynatıcısından, döngüyle çalar
      enableVibration: true,
      vibrationPattern: _titresim,
    ));
    await android?.createNotificationChannel(AndroidNotificationChannel(
      _titresimKanal,
      'Durak alarmı (titreşim)',
      description: 'Sessiz, yalnızca titreşen durak alarmı',
      importance: Importance.max,
      playSound: false,
      enableVibration: true,
      vibrationPattern: _titresim,
    ));
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      _yolKanal,
      'Yolculuk durumu',
      description: 'Durağa kalan mesafe',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
    ));
  }

  /// Gerekli izinleri ister. Sorun varsa kullanıcıya gösterilecek mesajı döndürür.
  static Future<String?> izinler() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Telefonun konum servisi kapalı. Ayarlardan konumu aç.';
    }
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied) return 'Konum izni verilmedi.';
    if (izin == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return 'Konum izni kalıcı olarak reddedilmiş. Ayarlardan izin ver.';
    }

    final android = bildirim.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    try {
      // Android 14+: kilit ekranında tam ekran alarm için
      await android?.requestFullScreenIntentPermission();
    } catch (_) {}

    final ios = bildirim.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(alert: true, sound: true, badge: false, critical: false);
    return null;
  }

  static LocationSettings konumAyari({
    String baslik = 'Durak alarmı açık',
    String metin = 'İneceğin durağa yaklaşınca alarm çalacak. Uygulamayı kapatma.',
    int mesafe = 15,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: mesafe,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: baslik,
          notificationText: metin,
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: mesafe,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: mesafe);
  }

  /// Alarmı kurar. [esik] metre kala alarm çalar.
  static Future<String?> kur(Hat hat, Durak hedef, double esik,
      {UyariTuru tur = UyariTuru.sesVeTitresim}) async {
    final hata = await izinler();
    if (hata != null) return hata;
    await durdur();
    await Bekleme.durdur();
    durum.value = AlarmDurum(hat, hedef, esik, tur: tur);

    _abone = Geolocator.getPositionStream(locationSettings: konumAyari()).listen(
      (p) => _konum(p),
      onError: (_) {}, // kısa süreli sinyal kayıplarında takibi bırakma
    );
    return null;
  }

  static void _konum(Position p) {
    final d = durum.value;
    if (d == null) return;
    final kalan = mesafe(p.latitude, p.longitude, d.hedef.lat, d.hedef.lng);
    var yeni = d.yeni(kalan: kalan, dogruluk: p.accuracy);

    if (!d.caldi && kalan <= d.esik) {
      yeni = yeni.yeni(caldi: true);
      _cal(d.hedef, kalan, d.tur);
    }
    durum.value = yeni;

    // Kalan mesafe bildirimi yalnızca Android'de, kalıcı ve sessiz bir satır olarak güncellenir.
    // iPhone'da her güncelleme yeni bir bildirim gibi düştüğü için hiç gösterilmez;
    // kalan mesafe uygulamanın içinde görünür, alarm zamanı gelince tek bir uyarı çalar.
    final yazi = mesafeYaz(kalan);
    if (defaultTargetPlatform != TargetPlatform.android || yazi == _sonYazi || yeni.caldi) return _bitir(yeni, kalan, d);
    _sonYazi = yazi;
    bildirim.show(
      _yolId,
      '${d.hedef.ad} · $yazi',
      '${d.hat.ana.isEmpty ? d.hat.id : 'Hat ${d.hat.id}'} · alarm ${mesafeYaz(d.esik)} kala çalacak',
      const NotificationDetails(
        android: AndroidNotificationDetails(_yolKanal, 'Yolculuk durumu',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            onlyAlertOnce: true,
            showWhen: false),
      ),
    );
    _bitir(yeni, kalan, d);
  }

  static String? _sonYazi;

  static void _bitir(AlarmDurum yeni, double kalan, AlarmDurum d) {
    // Durağa vardıktan sonra pili korumak için takibi bitir.
    if (yeni.caldi && kalan < 40) {
      Future.delayed(const Duration(minutes: 2), () {
        if (identical(durum.value?.hedef, d.hedef)) durdur(alarmKalsin: true);
      });
    }
  }

  static Future<void> _cal(Durak hedef, double kalan, UyariTuru tur) =>
      uyar('${hedef.ad} durağına ${mesafeYaz(kalan)} kaldı. Hazırlan.', tur);

  /// Alarmı çalar: ses/titreşim döngüsü + kilit ekranı bildirimi.
  static Future<void> uyar(String metin, UyariTuru tur, {String baslik = 'UYAN — durağın geliyor'}) async {
    // 1) Uygulamanın kendi alarmı: sen susturana kadar sürer, iPhone'da sessiz moda rağmen duyulur
    caliyor.value = true;
    sesHatasi.value = null;
    if (tur.sesli) await _sesiCal();
    if (tur.titresimli) await _titresimBaslat();
    // Kendiliğinden 3 dakika sonra sus (pil için)
    Future.delayed(const Duration(minutes: 3), () { if (caliyor.value) _sustur(); });

    // 2) Bildirim: kilit ekranında görünür, Android'de tam ekran açılır
    final kanal = tur.sesli ? _alarmKanal : _titresimKanal;
    await bildirim.show(
      _alarmId,
      baslik,
      metin,
      NotificationDetails(
        android: AndroidNotificationDetails(
          kanal,
          tur.sesli ? 'Durak alarmı' : 'Durak alarmı (titreşim)',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          playSound: false, // ses uygulamanın kendi oynatıcısından geliyor
          enableVibration: tur.titresimli,
          vibrationPattern: _titresim,
          ongoing: true,
          autoCancel: false,
          actions: const [
            AndroidNotificationAction('uyandim', 'Uyandım', cancelNotification: true, showsUserInterface: true),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true, // yedek: uygulamanın sesi bir sebeple çalmazsa bildirim sesi duyulur
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
    );
  }

  /// Ses düzeyini en yükseğe çeker ve alarm sesini döngüyle çalar.
  static Future<void> _sesiCal() async {
    // Önce ses düzeyi: medya sesi kısıksa alarm duyulmaz. Eski düzey alarm bitince geri konur.
    try {
      final akim = _android ? AudioStream.alarm : AudioStream.music;
      await FlutterVolumeController.updateShowSystemUI(false);
      _eskiSes ??= await FlutterVolumeController.getVolume(stream: akim);
      await FlutterVolumeController.setVolume(1.0, stream: akim);
    } catch (_) {
      // Ses düzeyi değiştirilemese de alarm çalmaya devam eder
    }
    try {
      await AudioPlayer.global.setAudioContext(_sesOrtami);
      await _oynatici.setAudioContext(_sesOrtami);
      await _oynatici.setReleaseMode(ReleaseMode.loop);
      await _oynatici.setVolume(1.0);
      await _oynatici.play(AssetSource('alarm.wav'), volume: 1.0);
    } catch (e) {
      sesHatasi.value = 'Alarm sesi çalınamadı: $e';
    }
  }

  /// Güçlü, sürekli titreşim. Android'de en yüksek şiddetle; iPhone'da kısa aralıklarla tekrar eder.
  static Future<void> _titresimBaslat() async {
    _titret?.cancel();
    try {
      if (_android) {
        await Vibration.vibrate(
          pattern: [0, 1200, 300, 1200, 300],
          intensities: [0, 255, 0, 255, 0],
          repeat: 0, // sen susturana kadar
        );
      } else {
        await Vibration.vibrate(pattern: [0, 800, 150, 800], repeat: 0);
      }
    } catch (_) {}
    // Yedek (özellikle iPhone): her 700 ms'de bir sistem titreşimi + güçlü dokunuş
    HapticFeedback.vibrate();
    _titret = Timer.periodic(const Duration(milliseconds: 700), (_) {
      HapticFeedback.vibrate();
      HapticFeedback.heavyImpact();
    });
  }

  static Future<void> _sustur() async {
    caliyor.value = false;
    _titret?.cancel();
    _titret = null;
    try { await Vibration.cancel(); } catch (_) {}
    try { await _oynatici.stop(); } catch (_) {}
    final eski = _eskiSes;
    _eskiSes = null;
    if (eski != null) {
      try {
        await FlutterVolumeController.setVolume(eski, stream: _android ? AudioStream.alarm : AudioStream.music);
      } catch (_) {}
    }
  }

  static Future<void> uyandim() async {
    await _sustur();
    await bildirim.cancel(_alarmId);
  }

  /// Ayarlar ekranında uyarıyı denemek için 3 saniyelik örnek
  static Future<void> dene(UyariTuru tur) async {
    await _cal(const Durak('test', 'Deneme durağı', 0, 0), 0, tur);
    Future.delayed(const Duration(seconds: 4), uyandim);
  }

  static Future<void> durdur({bool alarmKalsin = false}) async {
    await _abone?.cancel();
    _abone = null;
    durum.value = null;
    await bildirim.cancel(_yolId);
    if (!alarmKalsin) await uyandim();
  }
}
