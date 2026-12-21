import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'veri.dart';

/// Yol tarifi: iki nokta arasında aktarmasız ya da tek aktarmalı otobüs seçenekleri.
/// Tamamen telefonda, durak ve hat verisinden hesaplanır; internet gerekmez.

class Yer {
  final String ad;
  final double lat, lng;
  const Yer(this.ad, this.lat, this.lng);

  Map<String, dynamic> json() => {'ad': ad, 'lat': lat, 'lng': lng};
  static Yer? jsondan(dynamic j) {
    if (j is! Map) return null;
    final ad = j['ad'], la = j['lat'], lo = j['lng'];
    if (ad is! String || la is! num || lo is! num) return null;
    return Yer(ad, la.toDouble(), lo.toDouble());
  }

  bool ayni(Yer o) => (lat - o.lat).abs() < 1e-5 && (lng - o.lng).abs() < 1e-5;
}

/// Popüler yerler: koordinatlar, o yerin adını taşıyan durakların ortalamasıdır.
const _konyaYerleri = <Yer>[
  Yer('Otogar', 37.94913, 32.51263),
  Yer('Zafer', 37.87127, 32.48969),
  Yer('Alaaddin', 37.87244, 32.49393),
  Yer('Mevlana Müzesi', 37.87045, 32.50629),
  Yer('Necmettin Erbakan Üni. (Köyceğiz)', 37.86491, 32.42014),
  Yer('Selçuk Üni. (Kampüs)', 38.01883, 32.51470),
  Yer('Bosna Hersek', 38.01082, 32.52393),
  Yer('Şehir Hastanesi', 37.85785, 32.54824),
  Yer('Meram Tıp', 37.88551, 32.43298),
  Yer('Selçuklu YHT Garı', 37.89682, 32.49945),
  Yer('Kule', 37.88790, 32.49497),
  Yer('Karatay Üni.', 37.86420, 32.53596),
  Yer('Sille', 37.92677, 32.41688),
  Yer('Meram Devlet Hastanesi', 37.86193, 32.44540),
  Yer('Kültürpark', 37.87377, 32.48903),
];

const _izmirYerleri = <Yer>[
  Yer('Konak', 38.41610, 27.12660),
  Yer('Otogar', 38.43000, 27.21280),
  Yer('Bornova Metro', 38.45850, 27.21420),
  Yer('Karşıyaka İskele', 38.45570, 27.12220),
  Yer('Alsancak Gar', 38.43890, 27.14770),
  Yer('Üçyol', 38.40500, 27.12000),
  Yer('Ege Üni. Hastanesi', 38.45750, 27.20890),
  Yer('Evka 3 Aktarma', 38.46580, 27.22860),
];

List<Yer> populerYerler() => Veri.plaka == 35 ? _izmirYerleri : (Veri.plaka == 42 ? _konyaYerleri : const []);

/// Herkesin sık kullandığı hazır rotalar (öğrenci, hastane, otogar…).
List<(Yer, Yer)> populerRotalar() {
  Yer y(String ad) => populerYerler().firstWhere((e) => e.ad == ad);
  if (Veri.plaka == 42) {
    return [
      (y('Otogar'), y('Zafer')),
      (y('Necmettin Erbakan Üni. (Köyceğiz)'), y('Bosna Hersek')),
      (y('Selçuk Üni. (Kampüs)'), y('Zafer')),
      (y('Otogar'), y('Alaaddin')),
      (y('Selçuklu YHT Garı'), y('Mevlana Müzesi')),
      (y('Zafer'), y('Şehir Hastanesi')),
      (y('Bosna Hersek'), y('Kule')),
      (y('Meram Tıp'), y('Zafer')),
    ];
  }
  if (Veri.plaka == 35) {
    return [
      (y('Otogar'), y('Konak')),
      (y('Karşıyaka İskele'), y('Bornova Metro')),
      (y('Üçyol'), y('Ege Üni. Hastanesi')),
      (y('Alsancak Gar'), y('Evka 3 Aktarma')),
    ];
  }
  return const [];
}

/// Bir otobüs bacağı: [hat] üzerinde [binis]. duraktan binip [inis]. durakta inilir.
class Bacak {
  final Hat hat;
  final int binis, inis;
  final double yolM; // otobüsle gidilen mesafe (durak durak)
  const Bacak(this.hat, this.binis, this.inis, this.yolM);
  Durak get binisDurak => hat.duraklar[binis];
  Durak get inisDurak => hat.duraklar[inis];
  int get durakSayisi => inis - binis;
  double get dakika => yolM / _otobusHiz + durakSayisi * 0.35;
}

class YolSecenegi {
  final List<Bacak> bacaklar; // 1 ya da 2 (aktarmalı)
  final double yuru1, aktarmaYuru, yuru2; // metre
  const YolSecenegi(this.bacaklar, this.yuru1, this.aktarmaYuru, this.yuru2);

  bool get aktarmali => bacaklar.length > 1;
  double get yuruToplam => yuru1 + aktarmaYuru + yuru2;
  int get dakika {
    var d = yuruToplam * _yuruKatsayi / _yuruHiz;
    for (final b in bacaklar) {
      d += b.dakika;
    }
    if (aktarmali) d += 6; // aktarmada ortalama bekleme
    return d.round().clamp(1, 600);
  }

  String get anahtar => bacaklar.map((b) => b.hat.ana).join('>');
}

const _otobusHiz = 320.0; // m/dk (~19 km/sa, trafik dahil; duraklarda ayrıca bekleme eklenir)
const _yuruHiz = 75.0; // m/dk
const _yuruKatsayi = 1.3; // kuş uçuşu → gerçek yürüme yolu
const _enFazlaYuru = 800.0; // biniş/iniş durağına en fazla yürüme
const _enFazlaAktarma = 300.0; // aktarmada iki durak arası en fazla yürüme

/// Kısa mesafeler için hızlı yaklaşık uzaklık (metre).
double _uzak(double la1, double lo1, double la2, double lo2) {
  const k = 111320.0;
  final x = (lo2 - lo1) * k * cos((la1 + la2) * pi / 360);
  final y = (la2 - la1) * k;
  return sqrt(x * x + y * y);
}

/// Hat başına durakların kümülatif mesafesi (bir kez hesaplanır).
final _kumulatif = <String, List<double>>{};
int _kumSurum = -1;
List<double> _kum(Hat h) {
  if (_kumSurum != Veri.surum) {
    _kumulatif.clear();
    _kumSurum = Veri.surum;
  }
  return _kumulatif.putIfAbsent(h.id, () {
    final l = List<double>.filled(h.duraklar.length, 0);
    for (var i = 1; i < h.duraklar.length; i++) {
      final a = h.duraklar[i - 1], b = h.duraklar[i];
      l[i] = l[i - 1] + _uzak(a.lat, a.lng, b.lat, b.lng);
    }
    return l;
  });
}

class YolBulucu {
  /// [a]'dan [b]'ye en iyi seçenekler (en hızlı önce). Önce aktarmasız; az ise tek aktarmalı da arar.
  static List<YolSecenegi> bul(Yer a, Yer b, {int enFazla = 6}) {
    final dogrudan = <String, YolSecenegi>{};
    final yakinA = <Hat, List<(int, double)>>{};
    final yakinB = <Hat, List<(int, double)>>{};

    for (final h in Veri.hatlar) {
      final la = <(int, double)>[], lb = <(int, double)>[];
      for (var i = 0; i < h.duraklar.length; i++) {
        final d = h.duraklar[i];
        final da = _uzak(a.lat, a.lng, d.lat, d.lng);
        if (da <= _enFazlaYuru) la.add((i, da));
        final db = _uzak(b.lat, b.lng, d.lat, d.lng);
        if (db <= _enFazlaYuru) lb.add((i, db));
      }
      if (la.isNotEmpty) yakinA[h] = la;
      if (lb.isNotEmpty) yakinB[h] = lb;
      if (la.isEmpty || lb.isEmpty) continue;
      final kum = _kum(h);
      YolSecenegi? en;
      for (final (i, da) in la) {
        for (final (j, db) in lb) {
          if (j <= i) continue;
          final s = YolSecenegi([Bacak(h, i, j, kum[j] - kum[i])], da, 0, db);
          if (en == null || s.dakika < en.dakika) en = s;
        }
      }
      if (en != null) {
        final eski = dogrudan[h.ana];
        if (eski == null || en.dakika < eski.dakika) dogrudan[h.ana] = en;
      }
    }

    final sonuc = dogrudan.values.toList()..sort((x, y) => x.dakika.compareTo(y.dakika));
    // Aktarmasız seçenek varsa ama çok uzunsa (ör. dolambaçlı), aktarmalılar da gösterilsin
    final enIyi = sonuc.isEmpty ? 1 << 30 : sonuc.first.dakika;
    if (sonuc.length < 3 || enIyi > 45) {
      sonuc.addAll(_aktarmali(yakinA, yakinB, dogrudan.keys.toSet(), enIyi));
      sonuc.sort((x, y) => x.dakika.compareTo(y.dakika));
    }
    // En iyiden çok daha uzun (dolambaçlı) seçenekleri gösterme
    if (sonuc.isNotEmpty) {
      final sinir = sonuc.first.dakika * 1.8 + 10;
      sonuc.removeWhere((s) => s.dakika > sinir);
    }
    return sonuc.take(enFazla).toList();
  }

  static List<YolSecenegi> _aktarmali(
    Map<Hat, List<(int, double)>> yakinA,
    Map<Hat, List<(int, double)>> yakinB,
    Set<String> dogrudanAnalar,
    int dogrudanEnIyi,
  ) {
    final bulunan = <String, YolSecenegi>{};
    for (final h1 in yakinA.keys) {
      if (dogrudanAnalar.contains(h1.ana)) continue;
      // Bu hatta binilecek en yakın durak
      final (i1, w1) = yakinA[h1]!.reduce((x, y) => x.$2 <= y.$2 ? x : y);
      final kum1 = _kum(h1);
      for (final h2 in yakinB.keys) {
        if (h2.ana == h1.ana || dogrudanAnalar.contains(h2.ana)) continue;
        final (j2, w2) = yakinB[h2]!.reduce((x, y) => x.$2 <= y.$2 ? x : y);
        if (j2 == 0) continue;
        final kum2 = _kum(h2);
        YolSecenegi? en;
        for (var k = i1 + 1; k < h1.duraklar.length; k++) {
          final dk = h1.duraklar[k];
          for (var l = 0; l < j2; l++) {
            final dl = h2.duraklar[l];
            // Hızlı ön eleme (yaklaşık 300 m'lik kare)
            if ((dk.lat - dl.lat).abs() > 0.003 || (dk.lng - dl.lng).abs() > 0.004) continue;
            final ay = _uzak(dk.lat, dk.lng, dl.lat, dl.lng);
            if (ay > _enFazlaAktarma) continue;
            final s = YolSecenegi(
              [Bacak(h1, i1, k, kum1[k] - kum1[i1]), Bacak(h2, l, j2, kum2[j2] - kum2[l])],
              w1,
              ay,
              w2,
            );
            if (en == null || s.dakika < en.dakika) en = s;
          }
        }
        if (en == null) continue;
        if (en.dakika > dogrudanEnIyi + 5) continue; // aktarmasızdan belirgin uzunsa gösterme
        final eski = bulunan[en.anahtar];
        if (eski == null || en.dakika < eski.dakika) bulunan[en.anahtar] = en;
      }
    }
    final l = bulunan.values.toList()..sort((x, y) => x.dakika.compareTo(y.dakika));
    return l.take(4).toList();
  }
}

/// Senin sık aradığın rotalar (yalnızca telefonda saklanır).
class RotaGecmisi {
  static const _anahtar = 'rota_gecmisi';

  static Future<List<(Yer, Yer, int)>> oku() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = jsonDecode(p.getString('${_anahtar}_${Veri.plaka}') ?? '[]') as List;
      final r = <(Yer, Yer, int, int)>[];
      for (final e in l) {
        final a = Yer.jsondan(e['a']), b = Yer.jsondan(e['b']);
        if (a != null && b != null) r.add((a, b, (e['n'] as num?)?.toInt() ?? 1, (e['t'] as num?)?.toInt() ?? 0));
      }
      // Önce en çok gidilen, eşitse en yeni
      r.sort((x, y) => y.$3 != x.$3 ? y.$3.compareTo(x.$3) : y.$4.compareTo(x.$4));
      return [for (final e in r) (e.$1, e.$2, e.$3)];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> ekle(Yer a, Yer b) async {
    final p = await SharedPreferences.getInstance();
    final anahtar = '${_anahtar}_${Veri.plaka}';
    List l;
    try {
      l = jsonDecode(p.getString(anahtar) ?? '[]') as List;
    } catch (_) {
      l = [];
    }
    final simdi = DateTime.now().millisecondsSinceEpoch;
    final i = l.indexWhere((e) {
      final x = Yer.jsondan(e['a']), y = Yer.jsondan(e['b']);
      return x != null && y != null && x.ad == a.ad && y.ad == b.ad;
    });
    if (i >= 0) {
      l[i]['n'] = ((l[i]['n'] as num?)?.toInt() ?? 1) + 1;
      l[i]['t'] = simdi;
      l[i]['a'] = a.json();
      l[i]['b'] = b.json();
    } else {
      l.add({'a': a.json(), 'b': b.json(), 'n': 1, 't': simdi});
    }
    // En fazla 20 rota tut (en eskiler silinir)
    l.sort((x, y) => ((y['t'] as num?) ?? 0).compareTo((x['t'] as num?) ?? 0));
    if (l.length > 20) l = l.sublist(0, 20);
    await p.setString(anahtar, jsonEncode(l));
  }

  static Future<void> sil(Yer a, Yer b) async {
    final p = await SharedPreferences.getInstance();
    final anahtar = '${_anahtar}_${Veri.plaka}';
    try {
      final l = jsonDecode(p.getString(anahtar) ?? '[]') as List;
      l.removeWhere((e) {
        final x = Yer.jsondan(e['a']), y = Yer.jsondan(e['b']);
        return x != null && y != null && x.ad == a.ad && y.ad == b.ad;
      });
      await p.setString(anahtar, jsonEncode(l));
    } catch (_) {}
  }
}
