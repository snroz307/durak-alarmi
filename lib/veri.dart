import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Bir durak: kod (ör. 1523a), ad ve konum.
class Durak {
  final String kod;
  final String ad;
  final double lat;
  final double lng;
  const Durak(this.kod, this.ad, this.lat, this.lng);

  String get etiket => '$ad (${kod.toUpperCase()})';
}

/// Bir hat: ATUS'taki sırayla gidiş-dönüş durak listesi.
class Hat {
  final String id; // ör. 114-A
  final String ad; // ör. Abdülhamid Han Cad
  final String ana; // ör. 114 (yoğunluk verisi bu numarayla tutulur)
  final String ozet; // ör. Köyceğiz Turnike → … → Gökçeyer
  final List<Durak> duraklar;
  const Hat(this.id, this.ad, this.ana, this.ozet, this.duraklar);
}

/// Uygulamanın içine gömülü veriler (assets klasörü).
class Veri {
  static List<Hat> hatlar = [];
  static Map<String, Durak> duraklar = {};

  /// ana hat no → [hafta içi, cumartesi, pazar] → 24 saatlik ortalama biniş
  static Map<String, List<List<int>>> yogunluk = {};
  static Map<String, int> yillik = {};

  /// Yüklü verinin ili (42 Konya, 35 İzmir) ve her yüklemede artan sürüm.
  static int plaka = 0;
  static int surum = 0;
  static bool _yogunlukYuklu = false;

  static Future<void> yukle([int il = 42]) async {
    if (il != 35) il = 42;
    if (il == plaka) return;
    final on = il == 35 ? 'assets/izmir_' : 'assets/';
    final d = jsonDecode(await rootBundle.loadString('${on}duraklar.json'))
        as Map<String, dynamic>;
    duraklar = d.map((k, v) {
      final l = v as List;
      return MapEntry(k, Durak(k, l[0] as String, (l[1] as num).toDouble(), (l[2] as num).toDouble()));
    });

    final h = jsonDecode(await rootBundle.loadString('${on}hatlar.json')) as List;
    hatlar = h.map((x) {
      final m = x as Map<String, dynamic>;
      final kodlar = (m['s'] as List).cast<String>();
      final liste = kodlar.map((k) => duraklar[k.toLowerCase()]).whereType<Durak>().toList();
      return Hat(m['id'] as String, m['ad'] as String, m['ana'] as String, m['to'] as String, liste);
    }).toList();
    plaka = il;
    surum++;

    if (_yogunlukYuklu) return;
    _yogunlukYuklu = true;
    final y = jsonDecode(await rootBundle.loadString('assets/yogunluk.json'))
        as Map<String, dynamic>;
    yogunluk = y.map((k, v) {
      final gunler = (v['h'] as List)
          .map((g) => (g as List).map((e) => (e as num).toInt()).toList())
          .toList();
      return MapEntry(k, gunler);
    });
    yillik = y.map((k, v) => MapEntry(k, (v['y'] as num).toInt()));
  }

  /// ATUS'ta olmayan ama 2021 hat-durak verisinde yönleri yazan hatlar.
  static const _ekAdlar = {
    '3': 'Meram Dere – Samanpazarı',
    '5': 'Eski Kunduracılar – Samanpazarı',
    '14': 'Eski Kunduracılar – Eski Garaj',
    '15': 'Aydoğdu – Samanpazarı',
    '43': 'Pınarbaşı – Samanpazarı',
    '44': 'Sanayi – Samanpazarı',
    '73': 'Meram Dere – Samanpazarı',
  };

  static bool adVar(String ana) => hatlar.any((h) => h.ana == ana) || (plaka == 42 && _ekAdlar.containsKey(ana));

  static String hatAdi(String ana) {
    final ad = hatlar.where((h) => h.ana == ana).map((h) => h.ad).toSet();
    if (ad.isNotEmpty) return ad.join(' / ');
    return (plaka == 42 ? _ekAdlar[ana] : null) ?? 'Güzergâh adı veride yok';
  }
}

/// İki nokta arası mesafe (metre).
double mesafe(double la1, double lo1, double la2, double lo2) {
  const r = 6371000.0;
  final p = pi / 180;
  final a = pow(sin((la2 - la1) * p / 2), 2) +
      cos(la1 * p) * cos(la2 * p) * pow(sin((lo2 - lo1) * p / 2), 2);
  return 2 * r * asin(sqrt(a));
}

String mesafeYaz(double m) =>
    m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';

/// Türkçe harflere uygun küçük harf (arama için).
String kucuk(String s) => s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

/// 0 = hafta içi, 1 = cumartesi, 2 = pazar
int gunTipi(DateTime t) => t.weekday == DateTime.sunday ? 2 : (t.weekday == DateTime.saturday ? 1 : 0);

class Seviye {
  final String ad;
  final Color renk;
  final int binis;
  final double oran;
  const Seviye(this.ad, this.renk, this.binis, this.oran);
}

/// Tahmini yoğunluk: o saatteki ortalama biniş / hattın hafta içi en yoğun saati.
Seviye? seviye(String ana, int gun, int saat) {
  if (Veri.plaka != 42) return null; // tahmin yalnızca Konyakart verisiyle
  final c = Veri.yogunluk[ana];
  if (c == null) return null;
  final enCok = c[0].reduce(max).clamp(1, 1 << 30);
  final v = c[gun][saat];
  final r = v / enCok;
  if (v < 3) return Seviye('Sefer yok / çok az', Colors.grey, v, r);
  if (r < .35) return Seviye('Rahat', const Color(0xFF1F9D55), v, r);
  if (r < .7) return Seviye('Orta', const Color(0xFFE8A100), v, r);
  return Seviye('Yoğun', const Color(0xFFE4002B), v, r);
}

/// Yarım saatlik ayrıntı: [dakika] günün dakikası (0-1439). Saat başı değer ölçümdür;
/// buçuklu saatler iki saatin ortalamasıyla tahmin edilir.
int binisDk(String ana, int gun, int dakika) {
  final c = Veri.yogunluk[ana];
  if (c == null) return 0;
  final s = (dakika ~/ 60) % 24;
  if (dakika % 60 < 30) return c[gun][s];
  return ((c[gun][s] + c[gun][(s + 1) % 24]) / 2).round();
}

/// [seviye]'nin yarım saat ayrıntılı hali.
Seviye? seviyeDk(String ana, int gun, int dakika) {
  if (Veri.plaka != 42) return null;
  final c = Veri.yogunluk[ana];
  if (c == null) return null;
  final enCok = c[0].reduce(max).clamp(1, 1 << 30);
  final v = binisDk(ana, gun, dakika);
  final r = v / enCok;
  if (v < 3) return Seviye('Sefer yok / çok az', Colors.grey, v, r);
  if (r < .35) return Seviye('Rahat', const Color(0xFF1F9D55), v, r);
  if (r < .7) return Seviye('Orta', const Color(0xFFE8A100), v, r);
  return Seviye('Yoğun', const Color(0xFFE4002B), v, r);
}
