import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'hesap.dart';
import 'sehir.dart';
import 'sunucu_ayar.dart';

export 'hesap.dart' show SunucuHatasi;

/// Topluluk gönderisi: anlık durum, soru, cevap, doluluk bildirimi ya da hat puanı.
/// Yönetici panelinde şikâyet edilmiş bir paylaşım.
class Bildirilen {
  final int id;
  final DateTime zaman;
  final String tur;
  final String il;
  final String? hat;
  final String metin;
  final String takmaAd;
  final int sikayet;
  const Bildirilen(this.id, this.zaman, this.tur, this.il, this.hat, this.metin, this.takmaAd, this.sikayet);
  factory Bildirilen.json(Map<String, dynamic> j) => Bildirilen(
        (j['id'] as num).toInt(),
        DateTime.tryParse(j['olusturma'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        j['tur'] as String? ?? '',
        j['il'] as String? ?? '',
        j['hat'] as String?,
        j['metin'] as String? ?? '',
        j['takma_ad'] as String? ?? 'Yolcu',
        (j['sikayet'] as num?)?.toInt() ?? 0,
      );
}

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
  final bool dogrulandi; // doluluk: konumla otobüste olduğu doğrulandı mı
  bool benim = false; // bu paylaşımı okuyan kişi mi yazdı (kimlik gösterilmeden)
  Gonderi(this.id, this.zaman, this.tur, this.hat, this.durak, this.metin, this.takmaAd, this.deger, this.ustId,
      this.dogrulandi);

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
        (j['dogrulandi'] as bool?) ?? false,
      );
}

const dolulukAdlari = ['', 'Boş', 'Orta', 'Dolu', 'Aşırı dolu'];

/// Yolcuların son 20 dakikadaki bildirimlerinden bir hattın doluluk özeti.
class DolulukOzet {
  final double ortalama; // 1-4
  final int adet;
  final int dogrulanan;
  final DateTime son;
  const DolulukOzet(this.ortalama, this.adet, this.dogrulanan, this.son);
  String get ad => dolulukAdlari[ortalama.round().clamp(1, 4)];
}

/// Yolcunun paylaştığı canlı otobüs konumu (kim olduğu bilinmez).
class CanliOtobus {
  final String oturum;
  final String hat;
  final double lat;
  final double lng;
  final double? hiz; // m/sn
  final DateTime zaman;
  const CanliOtobus(this.oturum, this.hat, this.lat, this.lng, this.hiz, this.zaman);
}

String once(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'az önce';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} sa önce';
  return '${d.inDays} gün önce';
}

/// Supabase REST arayüzü. Okuma herkese açık; yazma işlemleri giriş ister ve sunucu işlevinden geçer.
class Sunucu {
  static bool get hazir => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  static String get _il => Sehirler.secili.value.kod;
  static const _sure = Duration(seconds: 15);
  static const _sutunlar = 'id,olusturma,tur,il,hat,durak,metin,takma_ad,deger,ust_id,dogrulandi';

  static Future<Map<String, String>> _baslik({bool girisZorunlu = false}) async {
    final t = await Hesap.token();
    if (t == null && girisZorunlu) throw const SunucuHatasi('Bunun için giriş yapmalısın.');
    return {
      'apikey': supabaseAnonKey,
      if (t != null) 'Authorization': 'Bearer $t',
      if (t == null && supabaseAnonKey.startsWith('eyJ')) 'Authorization': 'Bearer $supabaseAnonKey',
      'Content-Type': 'application/json',
    };
  }

  static Uri _adres(String yol, [Map<String, String>? q]) =>
      Uri.parse('$supabaseUrl/rest/v1/$yol').replace(queryParameters: q);

  /// Kullanıcı tarafında hızlı ön kontrol (asıl denetim sunucuda yapılır).
  static String? metinKontrol(String m) {
    final t = m.trim();
    if (t.isEmpty) return 'Bir şey yazmalısın.';
    if (t.length > 280) return 'En fazla 280 karakter.';
    if (RegExp(r'https?://|www\.', caseSensitive: false).hasMatch(t)) return 'Bağlantı paylaşılamaz.';
    if (RegExp(r'(\+?90|0)?\s*5\d{2}\s*\d{3}\s*\d{2}\s*\d{2}').hasMatch(t)) return 'Telefon numarası paylaşılamaz.';
    if (RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+').hasMatch(t)) return 'E-posta adresi paylaşılamaz.';
    return null;
  }

  static Future<List<Gonderi>> liste({
    required List<String> turler,
    String? hat,
    int? ustId,
    Duration? son,
    int limit = 60,
  }) async {
    if (!hazir) throw const SunucuHatasi('Sunucu ayarlanmadı');
    final q = <String, String>{
      'select': _sutunlar,
      'tur': 'in.(${turler.join(',')})',
      'order': 'olusturma.desc',
      'limit': '$limit',
    };
    if (ustId == null) q['il'] = 'eq.$_il';
    if (hat != null) q['hat'] = 'eq.$hat';
    if (ustId != null) q['ust_id'] = 'eq.$ustId';
    if (son != null) q['olusturma'] = 'gte.${DateTime.now().toUtc().subtract(son).toIso8601String()}';
    final r = await http.get(_adres('gonderiler', q), headers: await _baslik()).timeout(_sure);
    if (r.statusCode != 200) throw SunucuHatasi('Sunucu hatası ${r.statusCode}');
    final l = (jsonDecode(r.body) as List).map((e) => Gonderi.json(e as Map<String, dynamic>)).toList();
    await _benimOlanlariIsaretle(l);
    return l;
  }

  /// Giriş yapılmışsa listedeki kendi paylaşımlarını işaretler ("Sil" menüsü için).
  static Future<void> _benimOlanlariIsaretle(List<Gonderi> l) async {
    if (!Hesap.girisli || l.isEmpty) return;
    try {
      final r = await http
          .post(_adres('rpc/benim_olanlar'),
              headers: await _baslik(girisZorunlu: true), body: jsonEncode({'p_ids': [for (final g in l) g.id]}))
          .timeout(_sure);
      if (r.statusCode != 200) return;
      final benim = {for (final e in jsonDecode(r.body) as List) (e is num ? e : (e as Map).values.first as num).toInt()};
      for (final g in l) {
        g.benim = benim.contains(g.id);
      }
    } catch (_) {}
  }

  /// Anlık durum, soru, cevap ya da puan gönderir. Sunucuda yapay zekâ denetiminden geçer;
  /// uygun bulunmazsa sebebiyle birlikte [SunucuHatasi] fırlatır.
  static Future<void> gonder({
    required String tur,
    String metin = '',
    String? hat,
    String? durak,
    int? deger,
    int? ustId,
  }) async {
    await Hesap.islev({
      'islem': 'gonderi',
      'tur': tur,
      'il': _il,
      'metin': metin.trim(),
      'hat': hat,
      'durak': durak,
      'deger': deger,
      'ust_id': ustId,
    });
  }

  /// Doluluk bildirimi. Konum yalnızca sunucuda "otobüste mi?" kontrolü için kullanılır, kaydedilmez.
  /// Dönen değer: bildirim konumla doğrulandı mı.
  static Future<bool> dolulukBildir({
    required String hat,
    required int deger,
    required double lat,
    required double lng,
    required double dogruluk,
  }) async {
    final j = await Hesap.islev({
      'islem': 'doluluk',
      'il': _il,
      'hat': hat,
      'deger': deger,
      'lat': lat,
      'lng': lng,
      'dogruluk': dogruluk,
    });
    return (j['dogrulandi'] as bool?) ?? false;
  }

  /// Kullanıcının kendi paylaşımını siler (sunucu yalnızca sahibine izin verir).
  static Future<void> sil(int id) async {
    final r = await http
        .delete(_adres('gonderiler', {'id': 'eq.$id', 'select': 'id'}),
            headers: {...await _baslik(girisZorunlu: true), 'Prefer': 'return=representation'})
        .timeout(_sure);
    if (r.statusCode >= 300) throw SunucuHatasi('Silinemedi (${r.statusCode})');
    if ((jsonDecode(r.body) as List).isEmpty) throw const SunucuHatasi('Bu paylaşımı yalnızca yazan kişi silebilir.');
  }

  // ─────────────────────────── Yönetici (moderatör) ───────────────────────────

  /// Giriş yapan kullanıcı yönetici mi? (Yönetici menüsü ve "Kaldır" seçeneği buna göre görünür.)
  static final yonetici = ValueNotifier<bool>(false);

  static Future<void> yoneticiKontrol() async {
    if (!hazir || !Hesap.girisli) {
      yonetici.value = false;
      return;
    }
    try {
      final r = await http
          .post(_adres('rpc/ben_yonetici'), headers: await _baslik(girisZorunlu: true), body: '{}')
          .timeout(_sure);
      yonetici.value = r.statusCode == 200 && jsonDecode(r.body) == true;
    } catch (_) {
      yonetici.value = false;
    }
  }

  static Future<void> _yoneticiIslem(String islev, int id) async {
    final r = await http
        .post(_adres('rpc/$islev'), headers: await _baslik(girisZorunlu: true), body: jsonEncode({'gid': id}))
        .timeout(_sure);
    if (r.statusCode >= 300) {
      throw SunucuHatasi(r.body.contains('yönetici') ? 'Bu işlem için yönetici yetkisi gerekir.' : 'İşlem yapılamadı (${r.statusCode})');
    }
  }

  /// Yönetici: paylaşımı kaldırır (kimin yazdığına bakmaksızın).
  static Future<void> yoneticiSil(int id) => _yoneticiIslem('yonetici_sil', id);

  /// Yönetici: şikâyetleri temizler, paylaşım yayında kalır.
  static Future<void> yoneticiTemizle(int id) => _yoneticiIslem('yonetici_temizle', id);

  /// Yönetici: şikâyet edilen paylaşımlar.
  static Future<List<Bildirilen>> bildirilenler() async {
    final r = await http
        .post(_adres('rpc/yonetici_bildirilenler'), headers: await _baslik(girisZorunlu: true), body: '{}')
        .timeout(_sure);
    if (r.statusCode != 200) throw SunucuHatasi('Liste alınamadı (${r.statusCode})');
    return [for (final e in jsonDecode(r.body) as List) Bildirilen.json(e as Map<String, dynamic>)];
  }

  static Future<void> sikayet(int id) async {
    final r = await http
        .post(_adres('rpc/sikayet_et'), headers: await _baslik(girisZorunlu: true), body: jsonEncode({'gid': id}))
        .timeout(_sure);
    if (r.statusCode >= 300) throw SunucuHatasi('Bildirilemedi (${r.statusCode})');
  }

  /// Seçili ildeki hatların son 20 dakikalık doluluk özeti (hat no → özet).
  static Future<Map<String, DolulukOzet>> doluluklar() async {
    if (!hazir) return {};
    final r = await http
        .post(_adres('rpc/doluluk_ozet'), headers: await _baslik(), body: jsonEncode({'p_il': _il}))
        .timeout(_sure);
    if (r.statusCode != 200) throw SunucuHatasi('Sunucu hatası ${r.statusCode}');
    final m = <String, DolulukOzet>{};
    for (final e in jsonDecode(r.body) as List) {
      final j = e as Map<String, dynamic>;
      m[j['hat'] as String] = DolulukOzet(
        (j['seviye'] as num).toDouble(),
        (j['adet'] as num).toInt(),
        (j['dogrulanan'] as num).toInt(),
        DateTime.parse(j['son'] as String).toLocal(),
      );
    }
    return m;
  }

  // ───────────── Canlı konum paylaşımı ─────────────
  static double _yuvarla(double v) => (v * 10000).roundToDouble() / 10000; // ~11 m

  static Future<String> canliBaslat(String hat, double lat, double lng, double? hiz) async {
    final r = await http
        .post(
          _adres('canli_konumlar', {'select': 'oturum'}),
          headers: {...await _baslik(girisZorunlu: true), 'Prefer': 'return=representation'},
          body: jsonEncode({'il': _il, 'hat': hat, 'lat': _yuvarla(lat), 'lng': _yuvarla(lng), 'hiz': hiz}),
        )
        .timeout(_sure);
    if (r.statusCode != 201 && r.statusCode != 200) throw SunucuHatasi('Paylaşım başlatılamadı (${r.statusCode})');
    return ((jsonDecode(r.body) as List).first as Map)['oturum'] as String;
  }

  static Future<void> canliGuncelle(String oturum, double lat, double lng, double? hiz) async {
    final r = await http
        .patch(
          _adres('canli_konumlar', {'oturum': 'eq.$oturum'}),
          headers: {...await _baslik(girisZorunlu: true), 'Prefer': 'return=minimal'},
          body: jsonEncode({'lat': _yuvarla(lat), 'lng': _yuvarla(lng), 'hiz': hiz}),
        )
        .timeout(_sure);
    if (r.statusCode >= 300) throw SunucuHatasi('Konum gönderilemedi (${r.statusCode})');
  }

  static Future<void> canliBitir(String oturum) async {
    try {
      await http
          .delete(_adres('canli_konumlar', {'oturum': 'eq.$oturum'}), headers: await _baslik(girisZorunlu: true))
          .timeout(_sure);
    } catch (_) {
      // Silinemezse bile sunucu 5 dakika sonra kendisi siler
    }
  }

  /// Seçili ilde son 2 dakikada konumu güncellenen paylaşımlar (giriş gerektirir).
  static Future<List<CanliOtobus>> canliListe() async {
    if (!Hesap.girisli) return [];
    final r = await http
        .get(
          _adres('canli_konumlar', {'select': 'oturum,hat,lat,lng,hiz,guncelleme', 'il': 'eq.$_il'}),
          headers: await _baslik(girisZorunlu: true),
        )
        .timeout(_sure);
    if (r.statusCode != 200) throw SunucuHatasi('Sunucu hatası ${r.statusCode}');
    return (jsonDecode(r.body) as List).map((e) {
      final j = e as Map<String, dynamic>;
      return CanliOtobus(
        j['oturum'] as String,
        j['hat'] as String,
        (j['lat'] as num).toDouble(),
        (j['lng'] as num).toDouble(),
        (j['hiz'] as num?)?.toDouble(),
        DateTime.parse(j['guncelleme'] as String).toLocal(),
      );
    }).toList();
  }
}
