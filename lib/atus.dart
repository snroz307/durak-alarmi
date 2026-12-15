import 'dart:convert';

import 'package:http/http.dart' as http;

/// Bir duraktan geçecek bir otobüs (ATUS "Otobüsüm Nerede?" tablosundaki bir satır).
class Gelen {
  final String hat; // ör. 4-B
  final String ad; // ör. Meram Yeniyol Dörtokka
  final int? dk; // kalan dakika (0 = durakta), bilinmiyorsa null
  final String sureYazi; // sitenin yazdığı hali, ör. "3 dk"
  final String yon; // ör. Alaaddin
  const Gelen(this.hat, this.ad, this.dk, this.sureYazi, this.yon);
}

/// ATUS sitesinin "Otobüsüm Nerede?" sayfasının kullandığı veriyi okur.
///
/// DİKKAT: Bu, ATUS'un herkese açık belgelenmiş bir API'si değil; sitenin kendi
/// sayfası için kullandığı istek. Okul projesi / kişisel deneme içindir. Uygulama
/// herkese açılacaksa Konya Büyükşehir Belediyesi'nden izin ya da resmî API alınmalı.
class Atus {
  static const _kok = 'https://atus.konya.bel.tr/atus/';
  static const _ua = {'User-Agent': 'Mozilla/5.0 (Linux; Mobile) DurakAlarmi-okul-projesi'};
  static String _cerez = '';
  static String? _anahtar, _deger;
  static DateTime? _zaman;

  /// Durak numarası: uygulamadaki kodun sonundaki a/d harfi atılır (1523a → 1523).
  static String durakNo(String kod) => kod.replaceFirst(RegExp(r'[adAD]$'), '').toUpperCase();

  /// Sitenin istediği güvenlik anahtarını (CSRF) ve çerezi alır.
  static Future<void> _oturum(String durakNo) async {
    final r = await http
        .get(Uri.parse('${_kok}otobusum-nerede?durakNo=$durakNo'), headers: _ua)
        .timeout(const Duration(seconds: 15));
    final sc = r.headers['set-cookie'] ?? '';
    const nitelik = {'path', 'expires', 'domain', 'max-age', 'samesite', 'secure', 'httponly'};
    final cerezler = <String, String>{};
    for (final m in RegExp(r'(?:^|,)\s*([A-Za-z0-9_\-]+)=([^;,]*)').allMatches(sc)) {
      if (!nitelik.contains(m.group(1)!.toLowerCase())) cerezler[m.group(1)!] = m.group(2)!;
    }
    _cerez = cerezler.entries.map((e) => '${e.key}=${e.value}').join('; ');

    final k = RegExp(r'''data-csrf-key=["']([^"']+)''').firstMatch(r.body);
    final v = RegExp(r'''data-csrf-value=["']([^"']+)''').firstMatch(r.body);
    _anahtar = k?.group(1);
    _deger = v?.group(1);
    if (_anahtar == null || _deger == null) {
      // Yedek yol: gizli form alanı <input name="ATUS_..." value="...">
      final g = RegExp(r'''name=["'](ATUS_[A-Za-z0-9_]+)["'][^>]*value=["']([0-9a-fA-F]{16,})''').firstMatch(r.body);
      _anahtar = g?.group(1);
      _deger = g?.group(2);
    }
    if (_anahtar == null || _deger == null) {
      // Son yedek: sitenin güvenlik çerezi aynı değeri taşır (Payload'da görülen alan adı ATUS_ANC5RFA)
      for (final e in cerezler.entries) {
        if (e.key.startsWith('ATUS_') && RegExp(r'^[0-9a-fA-F]{16,}$').hasMatch(e.value)) {
          _anahtar = 'ATUS_ANC5RFA';
          _deger = e.value;
        }
      }
    }
    if (_anahtar == null || _deger == null) {
      throw Exception('ATUS güvenlik anahtarı bulunamadı (site değişmiş olabilir).');
    }
    _zaman = DateTime.now();
  }

  /// Bir duraktan geçecek otobüsleri ve kalan süreleri getirir.
  static Future<List<Gelen>> durakListesi(String durakNo) async {
    if (_deger == null || DateTime.now().difference(_zaman!) > const Duration(minutes: 15)) {
      await _oturum(durakNo);
    }
    Future<http.Response> iste() => http
        .post(
          Uri.parse('${_kok}otobusum-nerede-liste-getir'),
          headers: {
            ..._ua,
            'Cookie': _cerez,
            'X-Requested-With': 'XMLHttpRequest',
            'Referer': '${_kok}otobusum-nerede?durakNo=$durakNo',
          },
          body: {'durakNo': durakNo, _anahtar!: _deger!},
        )
        .timeout(const Duration(seconds: 15));

    var r = await iste();
    if (r.statusCode != 200 || !r.body.contains('veriTablo')) {
      await _oturum(durakNo); // anahtarın süresi dolmuş olabilir: yenile, bir kez daha dene
      r = await iste();
    }
    if (r.statusCode != 200) throw Exception('ATUS cevap vermedi (${r.statusCode}).');
    final m = jsonDecode(r.body);
    final html = (m is Map ? m['veriTablo'] : null) as String? ?? '';
    return _ayristir(html);
  }

  static String _temiz(String s) => s
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<Gelen> _ayristir(String html) {
    String hucre(String satir, String sinif) {
      final m = RegExp("class=['\"]$sinif['\"][^>]*>([\\s\\S]*?)</td>").firstMatch(satir);
      return m == null ? '' : _temiz(m.group(1)!);
    }

    final sonuc = <Gelen>[];
    for (final satir in html.split(RegExp(r'<tr[\s>]')).skip(1)) {
      final hat = hucre(satir, 'tdHatno').replaceAll(' ', '');
      if (hat.isEmpty) continue;
      final sure = hucre(satir, 'tdSure');
      final d = RegExp(r'(\d+)\s*dk', caseSensitive: false).firstMatch(sure);
      final dk = d != null
          ? int.parse(d.group(1)!)
          : (sure.toLowerCase().contains('durak') ? 0 : null);
      sonuc.add(Gelen(hat, hucre(satir, 'tdAdi'), dk, sure, hucre(satir, 'tdYon')));
    }
    sonuc.sort((a, b) => (a.dk ?? 999).compareTo(b.dk ?? 999));
    return sonuc;
  }
}
