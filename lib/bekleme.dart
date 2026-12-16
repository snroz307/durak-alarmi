import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'alarm.dart';
import 'atus.dart';
import 'izmir.dart';
import 'veri.dart';

class BeklemeDurum {
  final Durak durak;
  final String hat; // ör. 4-B
  final String yon; // ör. Alaaddin ('' = fark etmez)
  final int esikDk; // kaç dakika kala uyarsın
  final UyariTuru tur;
  final int? dk; // son okunan kalan süre
  final String? hata;
  final bool caldi;
  final DateTime? guncel;
  const BeklemeDurum(this.durak, this.hat, this.yon, this.esikDk, this.tur,
      {this.dk, this.hata, this.caldi = false, this.guncel});

  BeklemeDurum yeni({int? dk, String? hata, bool? caldi, DateTime? guncel}) =>
      BeklemeDurum(durak, hat, yon, esikDk, tur,
          dk: dk, hata: hata, caldi: caldi ?? this.caldi, guncel: guncel ?? this.guncel);
}

/// "Otobüsümü bekliyorum": ATUS'tan kalan süreyi 30 sn'de bir okur, eşiğe inince alarm çalar.
class Bekleme {
  static final durum = ValueNotifier<BeklemeDurum?>(null);
  static Timer? _zamanlayici;
  static StreamSubscription<Position>? _canliTut;

  static Future<String?> kur(Durak durak, String hat, String yon, int esikDk, UyariTuru tur) async {
    final hata = await Alarm.izinler();
    if (hata != null) return hata;
    await Alarm.durdur();
    await durdur();
    durum.value = BeklemeDurum(durak, hat, yon, esikDk, tur);

    // Konum takibi burada yalnızca uygulamayı arka planda (ekran kilitliyken) canlı tutmak için.
    _canliTut = Geolocator.getPositionStream(
      locationSettings: Alarm.konumAyari(
        baslik: 'Otobüs bekleniyor',
        metin: '$hat yaklaşınca alarm çalacak. Uygulamayı kapatma.',
        mesafe: 200,
      ),
    ).listen((_) {}, onError: (_) {});

    await _yokla();
    _zamanlayici = Timer.periodic(const Duration(seconds: 30), (_) => _yokla());
    return null;
  }

  static Future<void> _yokla() async {
    final d = durum.value;
    if (d == null) return;
    try {
      final liste = await canliGelenler(d.durak.kod);
      final uygun = liste.where((g) => g.hat == d.hat && (d.yon.isEmpty || g.yon == d.yon));
      int? enYakin;
      for (final g in uygun) {
        if (g.dk != null && (enYakin == null || g.dk! < enYakin)) enYakin = g.dk;
      }
      if (durum.value == null) return; // bu arada bitirilmiş olabilir
      var y = d.yeni(dk: enYakin, guncel: DateTime.now());
      if (!d.caldi && enYakin != null && enYakin <= d.esikDk) {
        y = y.yeni(dk: enYakin, caldi: true, guncel: DateTime.now());
        Alarm.uyar(
          enYakin == 0
              ? '${d.hat} ${d.durak.ad} durağına geldi!'
              : '${d.hat} $enYakin dk sonra ${d.durak.ad} durağında. Hazırlan.',
          d.tur,
          baslik: 'Otobüsün geliyor',
        );
      }
      durum.value = y;
    } catch (e) {
      if (durum.value != null) {
        durum.value = d.yeni(dk: d.dk, hata: '$canliKaynakAdi verisine ulaşılamadı, 30 sn sonra tekrar denenecek.');
      }
    }
  }

  static Future<void> durdur() async {
    _zamanlayici?.cancel();
    _zamanlayici = null;
    await _canliTut?.cancel();
    _canliTut = null;
    if (durum.value != null) {
      durum.value = null;
      await Alarm.uyandim();
    }
  }
}
