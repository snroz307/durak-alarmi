import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'sunucu_ayar.dart';

/// Kullanıcıya gösterilecek, Türkçe hata mesajı taşıyan hata.
class SunucuHatasi implements Exception {
  final String mesaj;
  const SunucuHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

class Kullanici {
  final String id;
  final String eposta;
  final String? takmaAd;
  const Kullanici(this.id, this.eposta, this.takmaAd);
}

/// E-posta + şifreyle hesap (Supabase Auth). Oturum anahtarları telefonun
/// güvenli kasasında (iPhone'da Keychain, Android'de şifreli depo) saklanır.
class Hesap {
  static const _depo = FlutterSecureStorage();
  static final durum = ValueNotifier<Kullanici?>(null);
  static String? _erisim;
  static String? _yenileme;
  static DateTime _bitis = DateTime(2000);

  static bool get girisli => durum.value != null;

  /// Giriş yapmış, e-postası doğrulanmış ve takma adı olan kullanıcı.
  static bool get hazir => durum.value?.takmaAd != null;

  static const _sure = Duration(seconds: 20);
  static Map<String, String> get _temel => {'apikey': supabaseAnonKey, 'Content-Type': 'application/json'};
  static Uri _auth(String yol, [Map<String, String>? q]) =>
      Uri.parse('$supabaseUrl/auth/v1/$yol').replace(queryParameters: q);

  static Future<void> yukle() async {
    try {
      final s = await _depo.read(key: 'oturum');
      if (s == null) return;
      final j = jsonDecode(s) as Map<String, dynamic>;
      _erisim = j['a'] as String?;
      _yenileme = j['r'] as String?;
      _bitis = DateTime.fromMillisecondsSinceEpoch((j['b'] as num).toInt());
      durum.value = Kullanici(j['id'] as String, j['e'] as String, j['t'] as String?);
      // Yenileme arka planda: internet yavaşsa açılış beklemesin
      unawaited(() async {
        try {
          await token();
          await profilGetir();
        } catch (_) {}
      }());
    } catch (_) {
      // Çevrimdışıysa kayıtlı oturumla devam edilir
    }
  }

  /// Geçerli erişim anahtarı; süresi dolmak üzereyse yenilenir. Giriş yoksa null.
  static Future<String?> token() async {
    if (_erisim == null) return null;
    if (DateTime.now().isBefore(_bitis.subtract(const Duration(seconds: 60)))) return _erisim;
    final r = await http
        .post(_auth('token', {'grant_type': 'refresh_token'}),
            headers: _temel, body: jsonEncode({'refresh_token': _yenileme}))
        .timeout(_sure);
    if (r.statusCode == 200) {
      await _oturumKaydet(jsonDecode(r.body) as Map<String, dynamic>);
      return _erisim;
    }
    if (r.statusCode == 400 || r.statusCode == 401 || r.statusCode == 403) {
      await _temizle();
      return null;
    }
    throw const SunucuHatasi('Sunucuya ulaşılamadı, internetini kontrol et.');
  }

  static Future<void> _oturumKaydet(Map<String, dynamic> j) async {
    _erisim = j['access_token'] as String?;
    _yenileme = j['refresh_token'] as String?;
    _bitis = DateTime.now().add(Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 3600));
    final u = j['user'] as Map<String, dynamic>?;
    final eski = durum.value;
    final id = (u?['id'] as String?) ?? eski?.id ?? '';
    final e = (u?['email'] as String?) ?? eski?.eposta ?? '';
    final ad = eski?.id == id ? eski?.takmaAd : null;
    durum.value = Kullanici(id, e, ad);
    await _diskeYaz();
  }

  static Future<void> _diskeYaz() async {
    final k = durum.value;
    if (k == null || _erisim == null) return;
    await _depo.write(
      key: 'oturum',
      value: jsonEncode({
        'a': _erisim,
        'r': _yenileme,
        'b': _bitis.millisecondsSinceEpoch,
        'id': k.id,
        'e': k.eposta,
        't': k.takmaAd,
      }),
    );
  }

  static Future<void> _temizle() async {
    _erisim = null;
    _yenileme = null;
    durum.value = null;
    await _depo.delete(key: 'oturum');
  }

  static String _hata(http.Response r) {
    String kod = '', msg = '';
    try {
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      kod = (j['error_code'] ?? j['error'] ?? '').toString();
      msg = (j['msg'] ?? j['error_description'] ?? j['message'] ?? '').toString();
    } catch (_) {}
    final m = msg.toLowerCase();
    if (kod == 'invalid_credentials' || m.contains('invalid login')) return 'E-posta ya da şifre yanlış.';
    if (kod == 'email_not_confirmed' || m.contains('not confirmed')) {
      return 'E-postanı henüz doğrulamadın. E-postana gelen kodu gir.';
    }
    if (kod == 'user_already_exists' || m.contains('already registered')) {
      return 'Bu e-postayla zaten bir hesap var. Giriş yapabilirsin.';
    }
    if (kod == 'weak_password' || m.contains('password should')) return 'Şifre çok zayıf. Daha uzun bir şifre seç.';
    if (kod.contains('rate_limit') || r.statusCode == 429) return 'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.';
    if (kod == 'email_address_invalid' || m.contains('email address')) return 'E-posta adresi geçersiz.';
    if (kod == 'otp_expired' || m.contains('token has expired') || m.contains('invalid')) {
      return 'Kod yanlış ya da süresi dolmuş. Yeni kod isteyebilirsin.';
    }
    if (kod == 'signup_disabled') return 'Yeni kayıtlar şu an kapalı.';
    return 'Bir sorun oldu (${r.statusCode}). Tekrar dene.';
  }

  static Future<http.Response> _post(String yol, Map<String, dynamic> govde, [Map<String, String>? q]) async {
    try {
      return await http.post(_auth(yol, q), headers: _temel, body: jsonEncode(govde)).timeout(_sure);
    } catch (_) {
      throw const SunucuHatasi('Sunucuya ulaşılamadı, internetini kontrol et.');
    }
  }

  /// Kayıt: e-postaya doğrulama kodu (ve bağlantı) gönderilir.
  static Future<void> kayit(String eposta, String sifre) async {
    final r = await _post('signup', {'email': eposta.trim(), 'password': sifre});
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
  }

  static Future<void> kodDogrula(String eposta, String kod, {bool sifreSifirlama = false}) async {
    final r = await _post('verify', {
      'type': sifreSifirlama ? 'recovery' : 'signup',
      'email': eposta.trim(),
      'token': kod.trim(),
    });
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
    await _oturumKaydet(jsonDecode(r.body) as Map<String, dynamic>);
    await profilGetir();
  }

  static Future<void> kodTekrarGonder(String eposta) async {
    final r = await _post('resend', {'type': 'signup', 'email': eposta.trim()});
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
  }

  static Future<void> giris(String eposta, String sifre) async {
    final r = await _post('token', {'email': eposta.trim(), 'password': sifre}, {'grant_type': 'password'});
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
    await _oturumKaydet(jsonDecode(r.body) as Map<String, dynamic>);
    await profilGetir();
  }

  static Future<void> sifreSifirlamaIste(String eposta) async {
    final r = await _post('recover', {'email': eposta.trim()});
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
  }

  static Future<void> yeniSifre(String sifre) async {
    final t = await token();
    if (t == null) throw const SunucuHatasi('Oturum bulunamadı.');
    final r = await http
        .put(_auth('user'), headers: {..._temel, 'Authorization': 'Bearer $t'}, body: jsonEncode({'password': sifre}))
        .timeout(_sure);
    if (r.statusCode != 200) throw SunucuHatasi(_hata(r));
  }

  static Future<void> cikis() async {
    final t = _erisim;
    await _temizle();
    if (t != null) {
      try {
        await http.post(_auth('logout'), headers: {..._temel, 'Authorization': 'Bearer $t'}).timeout(_sure);
      } catch (_) {}
    }
  }

  static Future<void> profilGetir() async {
    final k = durum.value;
    final t = await token();
    if (k == null || t == null) return;
    final r = await http.get(
      Uri.parse('$supabaseUrl/rest/v1/profiller').replace(queryParameters: {'select': 'takma_ad', 'id': 'eq.${k.id}'}),
      headers: {..._temel, 'Authorization': 'Bearer $t'},
    ).timeout(_sure);
    if (r.statusCode != 200) return;
    final l = jsonDecode(r.body) as List;
    durum.value = Kullanici(k.id, k.eposta, l.isEmpty ? null : (l.first as Map)['takma_ad'] as String?);
    await _diskeYaz();
  }

  /// Sunucu işlevini çağırır (yazma işlemlerinin hepsi buradan geçer).
  static Future<Map<String, dynamic>> islev(Map<String, dynamic> govde) async {
    final t = await token();
    if (t == null) throw const SunucuHatasi('Bunun için giriş yapmalısın.');
    http.Response r;
    try {
      r = await http
          .post(Uri.parse('$supabaseUrl/functions/v1/inecekvar'),
              headers: {..._temel, 'Authorization': 'Bearer $t'}, body: jsonEncode(govde))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const SunucuHatasi('Sunucuya ulaşılamadı, internetini kontrol et.');
    }
    Map<String, dynamic> j = {};
    try {
      j = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode == 404) throw const SunucuHatasi('Sunucu işlevi kurulmamış (README\'deki adımlara bak).');
    if (r.statusCode != 200) throw SunucuHatasi((j['hata'] as String?) ?? 'Sunucu hatası (${r.statusCode}).');
    return j;
  }

  /// Ad ve soyadı kaydeder. Sunucu denetler; herkese görünen ad "Ad S." biçimindedir.
  static Future<void> profilKaydet(String ad, String soyad, String kvkkSurum) async {
    final j = await islev({'islem': 'profil', 'ad': ad.trim(), 'soyad': soyad.trim(), 'kvkk_surum': kvkkSurum});
    final k = durum.value!;
    durum.value = Kullanici(k.id, k.eposta, j['takma_ad'] as String?);
    await _diskeYaz();
  }

  /// Hesabı ve bütün verilerini kalıcı olarak siler.
  static Future<void> hesapSil() async {
    await islev({'islem': 'hesap_sil'});
    await _temizle();
  }
}
