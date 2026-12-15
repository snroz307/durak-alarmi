import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'sunucu_ayar.dart';

/// Topluluk gönderisi: anlık durum, soru, cevap, doluluk bildirimi ya da hat puanı.
class Gonderi {
  final int id;
  final DateTime zaman;
  final String tur; // durum | soru | cevap | doluluk | puan
  final String? hat;
  final String? durak;
  final String metin;
  final String takmaAd;
  final int? deger; // doluluk 1-4 ya da puan 1-5
  final int? ustId; // cevaplar için sorunun id'si
  const Gonderi(this.id, this.zaman, this.tur, this.hat, this.durak, this.metin, this.takmaAd, this.deger, this.ustId);

  factory Gonderi.json(Map<String, dynamic> j) => Gonderi(
        (j['id'] as num).toInt(),
        DateTime.parse(j['olusturma'] as String).toLocal(),
        j['tur'] as String,
        j['hat'] as String?,
        j['durak'] as String?,
        (j['metin'] as String?) ?? '',
        (j['takma_ad'] as String?) ?? 'Yolcu',
        (j['deger'] as num?)?.toInt(),
        (j['ust_id'] as num?)?.toInt(),
      );
}

const dolulukAdlari = ['', 'Boş', 'Rahat', 'Kalabalık', 'Tıklım tıklım'];

/// Yolcuların son bildirimlerinden bir hattın doluluk özeti.
class DolulukOzet {
  final double ortalama; // 1-4
  final int adet;
  final DateTime son;
  const DolulukOzet(this.ortalama, this.adet, this.son);
  String get ad => dolulukAdlari[ortalama.round().clamp(1, 4)];
}

String once(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} sa önce';
  return '${d.inDays} gün önce';
}

/// Supabase'in REST arayüzü (ek paket gerektirmez).
class Sunucu {
  static bool get hazir => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  // Eski tip "anon" anahtarı (eyJ… ile başlar) Authorization'da da gönderilir;
  // yeni tip "publishable" anahtar (sb_publishable_…) yalnızca apikey başlığında.
  static Map<String, String> get _baslik => {
        'apikey': supabaseAnonKey,
        if (supabaseAnonKey.startsWith('eyJ')) 'Authorization': 'Bearer $supabaseAnonKey',
        'Content-Type': 'application/json',
      };

  static Uri _adres(String yol, [Map<String, String>? q]) =>
      Uri.parse('$supabaseUrl/rest/v1/$yol').replace(queryParameters: q);

  /// Kullanıcının takma adı ve bu kuruluma özel rastgele kimlik (şikâyet/spam takibi için).
  static Future<(String, String)> kimlik() async {
    final p = await SharedPreferences.getInstance();
    var c = p.getString('cihaz_id');
    if (c == null) {
      final r = Random.secure();
      c = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
      await p.setString('cihaz_id', c);
    }
    return (p.getString('takma_ad') ?? '', c);
  }

  static Future<void> takmaAdKaydet(String ad) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('takma_ad', ad.trim());
  }

  /// Kişisel bilgi ve bağlantı paylaşımını engelle (gizlilik için).
  static String? metinKontrol(String m) {
    final t = m.trim();
    if (t.isEmpty) return 'Bir şey yazmalısın.';
    if (t.length > 280) return 'En fazla 280 karakter.';
    if (RegExp(r'https?://|www\.', caseSensitive: false).hasMatch(t)) return 'Bağlantı paylaşılamaz.';
    if (RegExp(r'(\+?90|0)?\s*5\d{2}\s*\d{3}\s*\d{2}\s*\d{2}').hasMatch(t)) {
      return 'Telefon numarası paylaşılamaz.';
    }
    return null;
  }

  static Future<List<Gonderi>> liste({
    required List<String> turler,
    String? hat,
    int? ustId,
    Duration? son,
    int limit = 60,
  }) async {
    if (!hazir) throw Exception('Sunucu ayarlanmadı');
    final q = <String, String>{
      'select': '*',
      'tur': 'in.(${turler.join(',')})',
      'order': 'olusturma.desc',
      'limit': '$limit',
    };
    if (hat != null) q['hat'] = 'eq.$hat';
    if (ustId != null) q['ust_id'] = 'eq.$ustId';
    if (son != null) q['olusturma'] = 'gte.${DateTime.now().toUtc().subtract(son).toIso8601String()}';
    final r = await http.get(_adres('gonderiler', q), headers: _baslik).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('Sunucu hatası ${r.statusCode}');
    return (jsonDecode(r.body) as List).map((e) => Gonderi.json(e as Map<String, dynamic>)).toList();
  }

  static Future<void> gonder({
    required String tur,
    String metin = '',
    String? hat,
    String? durak,
    int? deger,
    int? ustId,
  }) async {
    if (!hazir) throw Exception('Sunucu ayarlanmadı');
    final (ad, cihaz) = await kimlik();
    final r = await http
        .post(_adres('gonderiler'),
            headers: {..._baslik, 'Prefer': 'return=minimal'},
            body: jsonEncode({
              'tur': tur,
              'metin': metin.trim(),
              'hat': hat,
              'durak': durak,
              'deger': deger,
              'ust_id': ustId,
              'takma_ad': ad.isEmpty ? 'Yolcu' : ad,
              'cihaz': cihaz,
            }))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 201 && r.statusCode != 200 && r.statusCode != 204) {
      throw Exception('Gönderilemedi (${r.statusCode})');
    }
  }

  static Future<void> sikayet(int id) async {
    if (!hazir) return;
    await http
        .post(_adres('rpc/sikayet_et'), headers: _baslik, body: jsonEncode({'gid': id}))
        .timeout(const Duration(seconds: 15));
  }

  /// Son [son] süredeki doluluk bildirimlerinin hat bazında özeti.
  static Future<Map<String, DolulukOzet>> doluluklar({Duration son = const Duration(minutes: 45)}) async {
    final l = await liste(turler: ['doluluk'], son: son, limit: 500);
    final top = <String, List<Gonderi>>{};
    for (final g in l) {
      if (g.hat == null || g.deger == null) continue;
      top.putIfAbsent(g.hat!, () => []).add(g);
    }
    return top.map((h, gs) => MapEntry(
        h,
        DolulukOzet(gs.map((g) => g.deger!).reduce((a, b) => a + b) / gs.length, gs.length,
            gs.map((g) => g.zaman).reduce((a, b) => a.isAfter(b) ? a : b))));
  }
}
