import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  final _soyad = TextEditingController();
  bool _aydinlatma = false;
  bool _riza = false;
  bool _gizli = true;
  bool _bekle = false;
  String? _hata;
  String? _bilgi;

  @override
  void dispose() {
    for (final c in [_eposta, _sifre, _sifre2, _kod, _ad, _soyad]) {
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
            var gitti = true;
            try {
              await Hesap.kodTekrarGonder(_eposta.text);
            } catch (_) {
              gitti = false; // az önce gönderildiyse sınır yüzünden reddedilir; eski kod hâlâ geçerli olabilir
            }
            _kod.clear();
            _git(_Adim.kod,
                bilgi: gitti
                    ? 'E-posta adresin henüz doğrulanmamış. ${_eposta.text.trim()} adresine yeni bir kod gönderdik.'
                    : 'E-posta adresin henüz doğrulanmamış. E-postana gelen son kodu gir.');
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
        _kod.clear();
        _git(_Adim.kod,
            bilgi: '${_eposta.text.trim()} adresine 6 haneli bir kod gönderdik. Gelen kutunu ve spam klasörünü kontrol et.');
      });

  /// Kullanıcı e-postadaki bağlantıya tıkladıktan sonra: aynı e-posta ve şifreyle giriş dene.
  Future<void> _dogruladim() => _calistir(() async {
        try {
          await Hesap.giris(_eposta.text, _sifre.text);
        } on SunucuHatasi catch (e) {
          if (e.mesaj.contains('doğrulamadın')) {
            throw const SunucuHatasi('Hesabın henüz doğrulanmamış görünüyor. E-postadaki bağlantıya tıkladığından emin ol; '
                'gelmediyse spam klasörüne bak ya da tekrar gönder.');
          }
          if (e.mesaj.contains('yanlış')) {
            _git(_Adim.giris, bilgi: 'Hesabın doğrulandı. E-posta ve şifrenle giriş yap.');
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

  Future<void> _koduOnayla() => _calistir(() async {
        if (!RegExp(r'^\d{6,10}$').hasMatch(_kod.text.trim())) throw const SunucuHatasi('E-postadaki 6 haneli kodu yaz.');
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
        _git(_Adim.sifreKod, bilgi: 'Bu e-postayla bir hesap varsa 6 haneli bir kod gönderdik.');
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
        if (_ad.text.trim().length < 2 || _soyad.text.trim().length < 2) {
          throw const SunucuHatasi('Adını ve soyadını yaz.');
        }
        await Hesap.profilKaydet(_ad.text, _soyad.text, kvkkSurum);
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
      _Adim.profil => 'Adın ve soyadın',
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

  /// Büyük, ortalı, yalnızca rakam alan kod kutusu. iPhone'da gelen kodu klavyenin üstünde önerir.
  Widget _kodAlani() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _kod,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 10),
          decoration: const InputDecoration(
            hintText: '••••••',
            border: OutlineInputBorder(),
            counterText: '',
          ),
          onChanged: (v) {
            if (v.length == 6 && _adim == _Adim.kod && !_bekle) _koduOnayla(); // 6 hane girilince kendiliğinden onayla
          },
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
          TextButton(
            onPressed: () {
              _kod.clear();
              _sifre.clear();
              _sifre2.clear();
              _git(_Adim.sifreUnuttum);
            },
            child: const Text('Şifremi unuttum'),
          ),
          const Divider(height: 24),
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
          const Text('📧  E-postana 6 haneli bir kod gönderdik',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('"İnecekVar doğrulama kodun" konulu e-postadaki kodu aşağıya yaz. Kod 10 dakika geçerli.',
              style: t.bodyMedium),
          const SizedBox(height: 16),
          _kodAlani(),
          _dugme('Onayla', _koduOnayla),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _bekle
                ? null
                : () => _calistir(() async {
                      await Hesap.kodTekrarGonder(_eposta.text);
                      _kod.clear();
                      _git(_Adim.kod, bilgi: 'Yeni kod gönderildi. Eski kod artık geçersiz.');
                    }),
            child: const Text('Kod gelmedi, tekrar gönder'),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('E-postada kod yerine bağlantı mı var?', style: TextStyle(fontSize: 14)),
            children: [
              const Text('Bağlantıya dokun (açılan sayfa hata verse bile hesabın doğrulanır), sonra buraya dönüp aşağıdaki düğmeye bas.',
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 10),
              if (_sifre.text.isEmpty) _alan(_sifre, 'Şifren', sifre: true),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: _bekle ? null : _dogruladim,
                child: const Text('Bağlantıya bastım, giriş yap'),
              ),
              const SizedBox(height: 8),
            ],
          ),
          TextButton(onPressed: () => _git(_Adim.giris), child: const Text('Giriş ekranına dön')),
        ],
      _Adim.sifreUnuttum => [
          Text('Hesabının e-postasını yaz, şifreni yenilemen için 6 haneli bir kod gönderelim.', style: t.bodyMedium),
          const SizedBox(height: 12),
          _alan(_eposta, 'E-posta', tip: TextInputType.emailAddress),
          _dugme('Kod gönder', _sifirlamaIste),
          TextButton(onPressed: () => _git(_Adim.giris), child: const Text('Vazgeç')),
        ],
      _Adim.sifreKod => [
          Text('E-postana gelen 6 haneli kodu ve yeni şifreni yaz.', style: t.bodyMedium),
          const SizedBox(height: 12),
          _kodAlani(),
          _alan(_sifre, 'Yeni şifre', sifre: true, ipucu: 'En az 8 karakter, harf ve rakam'),
          _alan(_sifre2, 'Yeni şifre (tekrar)', sifre: true),
          _dugme('Şifreyi kaydet', _yeniSifreKaydet),
        ],
      _Adim.profil => [
          Text('Paylaşımlarında adın ve soyadının yalnızca baş harfi görünür. Tam soyadın kimseye gösterilmez.',
              style: t.bodyMedium),
          const SizedBox(height: 16),
          _alan(_ad, 'Ad', ipucu: 'ör. Ayşe', uzunluk: 30),
          _alan(_soyad, 'Soyad', ipucu: 'ör. Yılmaz', uzunluk: 30),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _ad,
            builder: (_, a, __) => ValueListenableBuilder<TextEditingValue>(
              valueListenable: _soyad,
              builder: (_, s, __) => Text(
                a.text.trim().isEmpty || s.text.trim().isEmpty
                    ? 'Uygunsuz, şaka ya da anlamsız adlar kabul edilmez.'
                    : 'Paylaşımlarında "${a.text.trim().split(' ').first} ${s.text.trim()[0].toUpperCase()}." olarak görüneceksin.',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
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
