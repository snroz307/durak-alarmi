import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'alarm.dart';
import 'sunucu.dart';
import 'veri.dart';

class PaylasimDurum {
  final String hat;
  final DateTime basladi;
  final int gonderilen;
  final String? uyari;
  const PaylasimDurum(this.hat, this.basladi, this.gonderilen, this.uyari);
}

/// "Otobüsteyim" canlı konum paylaşımı.
/// Gizlilik: kimlik gösterilmez, en fazla 90 dakika sürer, otobüsten inildiği anlaşılınca
/// (son 4 dakikada yürüme hızının altında kalınca) kendiliğinden durur.
class Paylasim {
  static final durum = ValueNotifier<PaylasimDurum?>(null);
  static final bitisNedeni = ValueNotifier<String?>(null);
  static String? _oturum;
  static StreamSubscription<Position>? _abone;
  static Timer? _denetci;
  static DateTime _sonGonderim = DateTime(2000);
  static final _gecmis = <(DateTime, double, double)>[];
  static bool _gonderiyor = false;

  static const enUzun = Duration(minutes: 90);

  static Future<String?> baslat(String hat) async {
    if (durum.value != null) return 'Zaten paylaşım yapıyorsun.';
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
      return 'Konum izni gerekli. Ayarlar → İnecekVar → Konum bölümünden izin verebilirsin.';
    }
    final Position p;
    try {
      p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
    } catch (_) {
      return 'Konumun alınamadı. Açık bir yerde tekrar dene.';
    }
    if (p.accuracy > 100) return 'Konumun yeterince net değil. Birkaç saniye bekleyip tekrar dene.';
    try {
      _oturum = await Sunucu.canliBaslat(hat, p.latitude, p.longitude, p.speed >= 0 ? p.speed : null);
    } on SunucuHatasi catch (e) {
      return e.mesaj;
    } catch (_) {
      return 'Sunucuya ulaşılamadı, internetini kontrol et.';
    }
    _gecmis
      ..clear()
      ..add((DateTime.now(), p.latitude, p.longitude));
    _sonGonderim = DateTime.now();
    bitisNedeni.value = null;
    durum.value = PaylasimDurum(hat, DateTime.now(), 1, null);
    _abone = Geolocator.getPositionStream(
      locationSettings: Alarm.konumAyari(
        baslik: 'Konumun paylaşılıyor',
        metin: '$hat hattındaki yolculara yardım ediyorsun. Bitince uygulamadan durdur.',
        mesafe: 20,
      ),
    ).listen(_konum, onError: (_) {});
    _denetci = Timer.periodic(const Duration(seconds: 30), (_) => _denetle());
    return null;
  }

  static Future<void> _konum(Position p) async {
    final d = durum.value;
    if (d == null || _oturum == null || p.accuracy > 100) return;
    _gecmis.add((DateTime.now(), p.latitude, p.longitude));
    _gecmis.removeWhere((e) => DateTime.now().difference(e.$1) > const Duration(minutes: 6));
    if (_gonderiyor || DateTime.now().difference(_sonGonderim) < const Duration(seconds: 8)) return;
    _gonderiyor = true;
    try {
      await Sunucu.canliGuncelle(_oturum!, p.latitude, p.longitude, p.speed >= 0 ? p.speed : null);
      _sonGonderim = DateTime.now();
      durum.value = PaylasimDurum(d.hat, d.basladi, d.gonderilen + 1, null);
    } catch (_) {
      durum.value = PaylasimDurum(d.hat, d.basladi, d.gonderilen, 'Bağlantı zayıf, tekrar deneniyor…');
    } finally {
      _gonderiyor = false;
    }
  }

  static void _denetle() {
    final d = durum.value;
    if (d == null) return;
    if (DateTime.now().difference(d.basladi) > enUzun) {
      durdur(neden: 'Paylaşım 90 dakika dolduğu için kendiliğinden durdu.');
      return;
    }
    // 3 dakikadır hiç konum gönderilmediyse (hareket yok) paylaşımı bitir
    if (DateTime.now().difference(_sonGonderim) > const Duration(minutes: 3)) {
      durdur(neden: 'Bir süredir hareket etmediğin için paylaşım kendiliğinden durdu.');
      return;
    }
    // Son 4 dakikada yürüme hızının (≈ 7 km/sa) altında kaldıysa otobüsten inmiş say
    final sinir = DateTime.now().subtract(const Duration(minutes: 4));
    final eski = _gecmis.where((e) => e.$1.isBefore(sinir)).toList();
    if (eski.isEmpty || DateTime.now().difference(d.basladi) < const Duration(minutes: 5)) return;
    final a = eski.last, b = _gecmis.last;
    final sn = b.$1.difference(a.$1).inSeconds;
    if (sn <= 0) return;
    final hiz = mesafe(a.$2, a.$3, b.$2, b.$3) / sn; // m/sn
    if (hiz < 2.0) {
      durdur(neden: 'Otobüsten indin gibi görünüyor; gizliliğin için paylaşım kendiliğinden durdu.');
    }
  }

  static Future<void> durdur({String? neden}) async {
    await _abone?.cancel();
    _abone = null;
    _denetci?.cancel();
    _denetci = null;
    final o = _oturum;
    _oturum = null;
    durum.value = null;
    bitisNedeni.value = neden;
    _gecmis.clear();
    if (o != null) await Sunucu.canliBitir(o);
  }
}
