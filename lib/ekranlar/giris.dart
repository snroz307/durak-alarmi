import 'package:flutter/material.dart';

import '../hesap.dart';
import 'kvkk.dart';

/// Giriş gerekiyorsa giriş ekranını açar. Kullanıcı hazırsa (giriş + takma ad) true döner.
Future<bool> girisGerekli(BuildContext context) async {
  if (Hesap.hazir) return true;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GirisEkrani()));
  return Hesap.hazir;
}

enum _Adim { giris, kayit, kod, sifreUnuttum, sifreKod, profil }

class GirisEkrani extends StatefulWidget {
  const GirisEkrani({super.key});
  @override
  State<GirisEkrani> createState() => _GirisEkraniState();
}

class _GirisEkraniState extends State<GirisEkrani> {
  late _Adim _adim = Hesap.girisli ? _Adim.profil : _Adim.giris;
  final _eposta = TextEditingController();
  final _sifre = TextEditingController();
  final _sifre2 = TextEditingController();
  final _kod = TextEditingController();
  final _ad = TextEditingController();
  bool _aydinlatma = false;
  bool _riza = false;
  bool _gizli = true;
  bool _bekle = false;
  String? _hata;
  String? _bilgi;

  @override
  void dispose() {
    for (final c in [_eposta, _sifre, _sifre2, _kod, _ad]) {
      c.dispose();
    }
    super.dispose();
  }

  void _git(_Adim a, {String? bilgi}) => setState(() {
        _adim = a;
        _hata = null;
        _bilgi = bilgi;
      });

  Future<void> _calistir(Future<void> Function() is_) async {
    FocusScope.of(context).unfocus();
    setState(() { _bekle = true; _hata = null; });
    try {
      await is_();
    } on SunucuHatasi catch (e) {
      if (mounted) setState(() => _hata = e.mesaj);
    } catch (_) {
      if (mounted) setState(() => _hata = 'Bir sorun oldu. İnternetini kontrol edip tekrar dene.');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  bool _epostaGecerli() => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_eposta.text.trim());

  String? _sifreKontrol() {
    final s = _sifre.text;
    if (s.length < 8) return 'Şifre en az 8 karakter olmalı.';
    if (!RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Şifrede en az bir harf ve bir rakam olmalı.';
    }
    if (_sifre2.text != s) return 'Şifreler aynı değil.';
    return null;
  }

  Future<void> _girisYap() => _calistir(() async {
        if (!_epostaGecerli()) throw const SunucuHatasi('Geçerli bir e-posta adresi yaz.');
        try {
          await Hesap.giris(_eposta.text, _sifre.text);
        } on SunucuHatasi catch (e) {
          if (e.mesaj.contains('doğrulamadın')) {
            _git(_Adim.kod, bilgi: e.mesaj);
            return;
          }
          rethrow;
        }
        if (!mounted) return;
        if (Hesap.hazir) {
          Navigator.pop(context);
        } else {
          _git(_Adim.profil);
        }
      });

  Future<void> _kayitOl() => _calistir(() async {
        if (!_epostaGecerli()) throw const SunucuHatasi('Geçerli bir e-posta adresi yaz.');
        final s = _sifreKontrol();
        if (s != null) throw SunucuHatasi(s);
        if (!_aydinlatma || !_riza) throw const SunucuHatasi('Devam etmek için iki onay kutusunu da işaretlemelisin.');
        await Hesap.kayit(_eposta.text, _sifre.text);
        _git(_Adim.kod, bilgi: '${_eposta.text.trim()} adresine bir doğrulama kodu gönderdik. Gelen kutunu ve spam klasörünü kontrol et.');
      });

  Future<void> _koduOnayla() => _calistir(() async {
        if (!RegExp(r'^\d{6,10}$').hasMatch(_kod.text.trim())) throw const SunucuHatasi('E-postadaki kodu yaz.');
        await Hesap.kodDogrula(_eposta.text, _kod.text);
        if (!mounted) return;
        if (Hesap.hazir) {
          Navigator.pop(context);
        } else {
          _git(_Adim.profil);
        }
      });

  Future<void> _sifirlamaIste() => _calistir(() async {
        if (!_epostaGecerli()) throw const SunucuHatasi('Geçerli bir e-posta adresi yaz.');
        await Hesap.sifreSifirlamaIste(_eposta.text);
        _git(_Adim.sifreKod, bilgi: 'Bu e-postayla bir hesap varsa bir kod gönderdik.');
      });

  Future<void> _yeniSifreKaydet() => _calistir(() async {
        if (!RegExp(r'^\d{6,10}$').hasMatch(_kod.text.trim())) throw const SunucuHatasi('E-postadaki kodu yaz.');
        final s = _sifreKontrol();
        if (s != null) throw SunucuHatasi(s);
        await Hesap.kodDogrula(_eposta.text, _kod.text, sifreSifirlama: true);
        await Hesap.yeniSifre(_sifre.text);
        if (!mounted) return;
        if (Hesap.hazir) {
          Navigator.pop(context);
        } else {
          _git(_Adim.profil);
        }
      });

  Future<void> _profilKaydet() => _calistir(() async {
        if (!_aydinlatma || !_riza) throw const SunucuHatasi('Devam etmek için iki onay kutusunu da işaretlemelisin.');
        await Hesap.profilKaydet(_ad.text, kvkkSurum);
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final baslik = switch (_adim) {
      _Adim.giris => 'Giriş yap',
      _Adim.kayit => 'Hesap oluştur',
      _Adim.kod => 'E-postanı doğrula',
      _Adim.sifreUnuttum || _Adim.sifreKod => 'Şifreni yenile',
      _Adim.profil => 'Takma adını seç',
    };
    return Scaffold(
      appBar: AppBar(title: Text(baslik)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (_bilgi != null)
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_bilgi!))),
          ..._alanlar(t),
          if (_hata != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
            ),
        ]),
      ),
    );
  }

  Widget _alan(TextEditingController c, String etiket,
          {TextInputType? tip, bool sifre = false, String? ipucu, int? uzunluk}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: tip,
          obscureText: sifre && _gizli,
          autocorrect: false,
          enableSuggestions: !sifre,
          maxLength: uzunluk,
          decoration: InputDecoration(
            labelText: etiket,
            hintText: ipucu,
            suffixIcon: sifre
                ? IconButton(
                    icon: Icon(_gizli ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _gizli = !_gizli),
                  )
                : null,
          ),
        ),
      );

  Widget _dugme(String yazi, VoidCallback is_) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: _bekle ? null : is_,
        child: _bekle
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Text(yazi),
      );

  List<Widget> _onaylar() => [
        CheckboxListTile(
          value: _aydinlatma,
          onChanged: (v) => setState(() => _aydinlatma = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text('Aydınlatma Metni\'ni okudum.'),
          subtitle: GestureDetector(
            onTap: () => kvkkAc(context),
            child: const Text('Metni oku', style: TextStyle(decoration: TextDecoration.underline, fontWeight: FontWeight.w700)),
          ),
        ),
        CheckboxListTile(
          value: _riza,
          onChanged: (v) => setState(() => _riza = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text(acikRizaMetni, style: TextStyle(fontSize: 13)),
        ),
      ];

  List<Widget> _alanlar(TextTheme t) {
    return switch (_adim) {
      _Adim.giris => [
          Text('Paylaşım yapmak ve canlı konumları görmek için giriş yap.', style: t.bodyMedium),
          const SizedBox(height: 16),
          _alan(_eposta, 'E-posta', tip: TextInputType.emailAddress),
          _alan(_sifre, 'Şifre', sifre: true),
          _dugme('Giriş yap', _girisYap),
          TextButton(onPressed: () => _git(_Adim.sifreUnuttum), child: const Text('Şifremi unuttum')),
          const Divider(height: 32),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => _git(_Adim.kayit),
            child: const Text('Yeni hesap oluştur'),
          ),
        ],
      _Adim.kayit => [
          Text('Sahte hesapları önlemek için e-posta adresini doğrulayacağız. E-postan kimseye gösterilmez.',
              style: t.bodyMedium),
          const SizedBox(height: 16),
          _alan(_eposta, 'E-posta', tip: TextInputType.emailAddress),
          _alan(_sifre, 'Şifre', sifre: true, ipucu: 'En az 8 karakter, harf ve rakam'),
          _alan(_sifre2, 'Şifre (tekrar)', sifre: true),
          ..._onaylar(),
          const SizedBox(height: 8),
          _dugme('Kayıt ol', _kayitOl),
          TextButton(onPressed: () => _git(_Adim.giris), child: const Text('Zaten hesabım var')),
        ],
      _Adim.kod => [
          _alan(_kod, 'E-postadaki kod', tip: TextInputType.number, uzunluk: 10),
          _dugme('Doğrula', _koduOnayla),
          TextButton(
            onPressed: _bekle
                ? null
                : () => _calistir(() async {
                      await Hesap.kodTekrarGonder(_eposta.text);
                      _git(_Adim.kod, bilgi: 'Yeni kod gönderildi.');
                    }),
            child: const Text('Kodu tekrar gönder'),
          ),
          const Text('E-postadaki bağlantıya tıkladıysan doğrulama tamamlanmıştır; geri dönüp giriş yapabilirsin.',
              style: TextStyle(fontSize: 13)),
          TextButton(onPressed: () => _git(_Adim.giris), child: const Text('Giriş ekranına dön')),
        ],
      _Adim.sifreUnuttum => [
          _alan(_eposta, 'E-posta', tip: TextInputType.emailAddress),
          _dugme('Kod gönder', _sifirlamaIste),
          TextButton(onPressed: () => _git(_Adim.giris), child: const Text('Vazgeç')),
        ],
      _Adim.sifreKod => [
          _alan(_kod, 'E-postadaki kod', tip: TextInputType.number, uzunluk: 10),
          _alan(_sifre, 'Yeni şifre', sifre: true, ipucu: 'En az 8 karakter, harf ve rakam'),
          _alan(_sifre2, 'Yeni şifre (tekrar)', sifre: true),
          _dugme('Şifreyi kaydet', _yeniSifreKaydet),
        ],
      _Adim.profil => [
          Text('Paylaşımlarında e-postan değil, bu takma ad görünür.', style: t.bodyMedium),
          const SizedBox(height: 16),
          _alan(_ad, 'Takma ad', ipucu: 'ör. SelçukluYolcusu', uzunluk: 20),
          const Text('3-20 karakter; harf, rakam, nokta ve alt çizgi. Uygunsuz ya da resmi kurum gibi görünen adlar kabul edilmez.',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          ..._onaylar(),
          const SizedBox(height: 8),
          _dugme('Kaydet ve başla', _profilKaydet),
          TextButton(
            onPressed: () async {
              await Hesap.cikis();
              _git(_Adim.giris);
            },
            child: const Text('Çıkış yap'),
          ),
        ],
    };
  }
}
