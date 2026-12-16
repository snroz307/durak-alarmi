import 'dart:convert';

import 'package:http/http.dart' as http;

import 'atus.dart';
import 'veri.dart';

/// Seçili ilin canlı kaynağından durağa yaklaşan otobüsler (Konya: ATUS, İzmir: ESHOT açık veri).
Future<List<Gelen>> canliGelenler(String durakKodu) =>
    Veri.plaka == 35 ? Izmir.yaklasanlar(durakKodu) : Atus.durakListesi(Atus.durakNo(durakKodu));

String get canliKaynakAdi => Veri.plaka == 35 ? 'ESHOT' : 'ATUS';

/// İzmir Büyükşehir Belediyesi açık veri servisi (ESHOT canlı otobüs bilgisi).
/// https://acikveri.bizizmir.com — herkese açık, belgelenmiş API.
class Izmir {
  static const _taban = 'https://openapi.izmir.bel.tr/api/iztek';
  static const _sure = Duration(seconds: 15);

  static double? _sayi(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().replaceAll(',', '.'));
  }

  /// KoorX/KoorY hangisinin enlem olduğu kaynakta net değil: Türkiye'de enlem 35-43 arasındadır.
  static (double, double)? _konum(Map j) {
    final a = _sayi(j['KoorX']), b = _sayi(j['KoorY']);
    if (a == null || b == null || a == 0 || b == 0) return null;
    return (a > 34 && a < 43.5) ? (a, b) : (b, a);
  }

  static Future<dynamic> _getir(String yol) async {
    final r = await http.get(Uri.parse('$_taban/$yol')).timeout(_sure);
    if (r.statusCode == 204 || r.body.trim().isEmpty) return const [];
    if (r.statusCode != 200) throw Exception('İzmir canlı veri hatası ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// Hat + yön → gideceği yer (ör. "5-1" → "Üçkuyular İskele").
  static String _yonAdi(String hat, String yon) {
    final h = Veri.hatlar.where((x) => x.id == '$hat-$yon').firstOrNull;
    if (h == null) return yon == '1' ? 'Gidiş' : (yon == '2' ? 'Dönüş' : '');
    final p = h.ozet.split('→');
    return p.length > 1 ? p.last.trim() : h.ozet;
  }

  /// Durağa yaklaşan otobüsler. Kalan süre, kalan durak sayısı ve otobüsün uzaklığından tahmin edilir.
  static Future<List<Gelen>> yaklasanlar(String durakId) async {
    final j = await _getir('duragayaklasanotobusler/$durakId');
    final durak = Veri.duraklar[durakId];
    final l = <Gelen>[];
    for (final e in (j is List ? j : const [])) {
      if (e is! Map) continue;
      final hat = '${e['HatNumarasi'] ?? ''}'.trim();
      if (hat.isEmpty) continue;
      final kalan = _sayi(e['KalanDurakSayisi'])?.round();
      final k = _konum(e);
      int? dk;
      if (kalan != null) dk = kalan == 0 ? 0 : (kalan * 1.0).round();
      if (k != null && durak != null && kalan != 0) {
        final m = mesafe(k.$1, k.$2, durak.lat, durak.lng);
        final tahmin = (m * 1.3 / 5.5 / 60).round();
        dk = dk == null ? tahmin : (tahmin > dk ? tahmin : dk);
      }
      final yazi = kalan == null
          ? (dk == null ? '?' : '~$dk dk')
          : (kalan == 0 ? 'Durakta' : '$kalan durak · ~$dk dk');
      l.add(Gelen(hat, '${e['HatAdi'] ?? ''}'.trim(), dk, yazi, _yonAdi(hat, '${e['HattinYonu'] ?? ''}')));
    }
    l.sort((a, b) => (a.dk ?? 999).compareTo(b.dk ?? 999));
    return l;
  }

  /// Bir hattaki bütün otobüslerin resmi canlı konumu.
  static Future<List<(double, double, String)>> hatKonumlari(String hat) async {
    final j = await _getir('hatotobuskonumlari/$hat');
    final liste = j is Map ? (j['HatOtobusKonumlari'] as List? ?? const []) : (j is List ? j : const []);
    final l = <(double, double, String)>[];
    for (final e in liste) {
      if (e is! Map) continue;
      final k = _konum(e);
      if (k != null) l.add((k.$1, k.$2, _yonAdi(hat, '${e['Yon'] ?? ''}')));
    }
    return l;
  }
}
