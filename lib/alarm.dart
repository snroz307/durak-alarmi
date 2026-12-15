import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';

import 'veri.dart';

/// Bildirimdeki "Uyandım" düğmesine uygulama kapalıyken basılırsa çağrılır.
/// Bildirimi kapatmak yeterli olduğu için burada ek iş yapılmıyor.
@pragma('vm:entry-point')
void arkaPlanBildirim(NotificationResponse r) {}

class AlarmDurum {
  final Hat hat;
  final Durak hedef;
  final double esik; // alarmın çalacağı mesafe (m)
  final double? kalan; // hedefe kalan kuş uçuşu mesafe (m)
  final double? dogruluk; // GPS doğruluğu (m)
  final bool caldi;
  const AlarmDurum(this.hat, this.hedef, this.esik,
      {this.kalan, this.dogruluk, this.caldi = false});

  AlarmDurum yeni({double? kalan, double? dogruluk, bool? caldi}) => AlarmDurum(
      hat, hedef, esik,
      kalan: kalan ?? this.kalan,
      dogruluk: dogruluk ?? this.dogruluk,
      caldi: caldi ?? this.caldi);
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

  static const _alarmSesi = UriAndroidNotificationSound('content://settings/system/alarm_alert');
  static final _titresim = Int64List.fromList([0, 900, 400, 900, 400, 900]);

  static const _alarmKanal = 'durak_alarmi';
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
        if (r.actionId == 'uyandim') bildirim.cancel(_alarmId);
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
      playSound: true,
      sound: _alarmSesi,
      audioAttributesUsage: AudioAttributesUsage.alarm,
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

  static LocationSettings _konumAyari() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Durak alarmı açık',
          notificationText: 'İneceğin durağa yaklaşınca alarm çalacak. Uygulamayı kapatma.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15);
  }

  /// Alarmı kurar. [esik] metre kala alarm çalar.
  static Future<String?> kur(Hat hat, Durak hedef, double esik) async {
    final hata = await izinler();
    if (hata != null) return hata;
    await durdur();
    durum.value = AlarmDurum(hat, hedef, esik);

    _abone = Geolocator.getPositionStream(locationSettings: _konumAyari()).listen(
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
      _cal(d.hedef, kalan);
    }
    durum.value = yeni;

    bildirim.show(
      _yolId,
      '${d.hedef.ad} · ${mesafeYaz(kalan)}',
      'Hat ${d.hat.id} · alarm ${mesafeYaz(d.esik)} kala çalacak',
      const NotificationDetails(
        android: AndroidNotificationDetails(_yolKanal, 'Yolculuk durumu',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            onlyAlertOnce: true,
            showWhen: false),
      ),
    );

    // Durağa vardıktan sonra pili korumak için takibi bitir.
    if (yeni.caldi && kalan < 40) {
      Future.delayed(const Duration(minutes: 2), () {
        if (identical(durum.value?.hedef, d.hedef)) durdur(alarmKalsin: true);
      });
    }
  }

  static Future<void> _cal(Durak hedef, double kalan) async {
    await bildirim.show(
      _alarmId,
      'UYAN — durağın geliyor',
      '${hedef.ad} durağına ${mesafeYaz(kalan)} kaldı. Hazırlan.',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _alarmKanal,
          'Durak alarmı',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          sound: _alarmSesi,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          enableVibration: true,
          vibrationPattern: _titresim,
          ongoing: true,
          autoCancel: false,
          // FLAG_INSISTENT: kullanıcı kapatana kadar ses tekrar eder
          additionalFlags: Int32List.fromList(<int>[4]),
          actions: const [
            AndroidNotificationAction('uyandim', 'Uyandım', cancelNotification: true, showsUserInterface: true),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
    );
  }

  static Future<void> uyandim() => bildirim.cancel(_alarmId);

  static Future<void> durdur({bool alarmKalsin = false}) async {
    await _abone?.cancel();
    _abone = null;
    durum.value = null;
    await bildirim.cancel(_yolId);
    if (!alarmKalsin) await bildirim.cancel(_alarmId);
  }
}
