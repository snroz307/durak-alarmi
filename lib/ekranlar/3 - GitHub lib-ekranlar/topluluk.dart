import 'dart:async';

import 'package:flutter/material.dart';

import '../hesap.dart';
import '../sehir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'doluluk_bildir.dart';
import 'giris.dart';
import 'secici.dart';

/// Topluluk: anlık durum paylaşımları, soru-cevap ve hat puanları.
/// Okumak serbest; yazmak için doğrulanmış hesap gerekir ve her paylaşım yapay zekâyla denetlenir.
class ToplulukEkrani extends StatefulWidget {
  const ToplulukEkrani({super.key});
  @override
  State<ToplulukEkrani> createState() => _ToplulukEkraniState();
}

class _ToplulukEkraniState extends State<ToplulukEkrani> {
  int _bolum = 0; // 0 anlık, 1 soru-cevap, 2 puanlar

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!Sunucu.hazir) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        Text('Topluluk', style: t.headlineMedium),
        const SizedBox(height: 12),
        const Text('Topluluk sunucusu henüz ayarlanmadı. README.md dosyasındaki adımları yapıp '
            'lib/sunucu_ayar.dart dosyasına proje adresini ve anahtarını yaz.'),
      ]);
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
        child: Row(children: [
          Expanded(child: Text('Topluluk', style: t.headlineMedium)),
          ValueListenableBuilder<Kullanici?>(
            valueListenable: Hesap.durum,
            builder: (context, k, _) => TextButton.icon(
              onPressed: () => girisGerekli(context),
              icon: Icon(k?.takmaAd != null ? Icons.verified_user : Icons.person_outline, size: 20),
              label: Text(k?.takmaAd ?? 'Giriş yap'),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, icon: Icon(Icons.campaign_outlined), label: Text('Anlık')),
            ButtonSegment(value: 1, icon: Icon(Icons.help_outline), label: Text('Soru-cevap')),
            ButtonSegment(value: 2, icon: Icon(Icons.star_outline), label: Text('Puanlar')),
          ],
          selected: {_bolum},
          onSelectionChanged: (s) => setState(() => _bolum = s.first),
        ),
      ),
      Expanded(
        child: IndexedStack(index: _bolum, children: const [_Akis(), _SoruCevap(), _Puanlar()]),
      ),
    ]);
  }
}

/// Ortak: gönderi kartı (hat etiketi, takma ad, zaman, şikâyet).
class _Kart extends StatelessWidget {
  final Gonderi g;
  final VoidCallback? onTap;
  final Widget? alt;
  final VoidCallback? silindi;
  const _Kart(this.g, {this.onTap, this.alt, this.silindi});

  bool get _benim => g.benim;

  /// Yönetici: başkasının uygunsuz paylaşımını kaldırır.
  Future<void> _yoneticiSil(BuildContext context) async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yönetici olarak kaldır'),
        content: Text('${g.takmaAd} adlı kullanıcının bu paylaşımı herkes için kaldırılacak'
            '${g.tur == 'soru' ? ' (altındaki cevaplarla birlikte)' : ''}. Bu işlem kayda geçer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE4002B), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );
    if (evet != true || !context.mounted) return;
    final m = ScaffoldMessenger.of(context);
    try {
      await Sunucu.yoneticiSil(g.id);
      m.showSnackBar(const SnackBar(content: Text('Paylaşım kaldırıldı.')));
      silindi?.call();
    } on SunucuHatasi catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.mesaj)));
    } catch (_) {
      m.showSnackBar(const SnackBar(content: Text('Kaldırılamadı, internetini kontrol et.')));
    }
  }

  Future<void> _sil(BuildContext context) async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paylaşım silinsin mi?'),
        content: Text(g.tur == 'soru' ? 'Soru ve altındaki bütün cevaplar kalıcı olarak silinir.' : 'Bu paylaşım kalıcı olarak silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (evet != true || !context.mounted) return;
    final m = ScaffoldMessenger.of(context);
    try {
      await Sunucu.sil(g.id);
      m.showSnackBar(const SnackBar(content: Text('Paylaşım silindi.')));
      silindi?.call();
    } on SunucuHatasi catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.mesaj)));
    } catch (_) {
      m.showSnackBar(const SnackBar(content: Text('Silinemedi, internetini kontrol et.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (g.hat != null) HatEtiketi(g.hat!),
                  Text(g.takmaAd, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(once(g.zaman), style: const TextStyle(fontSize: 12)),
                  if (g.tur == 'durum' && g.hat != null && g.dogrulandi)
                    const Text('✓ otobüsten', style: TextStyle(fontSize: 12, color: Color(0xFF1F9D55), fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                if (g.tur == 'puan' && g.deger != null)
                  Text('★' * g.deger!, style: const TextStyle(color: Color(0xFFE8A100))),
                if (g.metin.isNotEmpty) Text(g.metin),
                if (alt != null) alt!,
              ]),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (secim) async {
                if (secim == 'sil') return _sil(context);
                if (secim == 'yonetici') return _yoneticiSil(context);
                if (!await girisGerekli(context)) return;
                try {
                  await Sunucu.sikayet(g.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Teşekkürler, bildirildi. 3 farklı kişinin şikâyet ettiği paylaşım gizlenir.')));
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bildirilemedi.')));
                  }
                }
              },
              itemBuilder: (_) => [
                if (_benim) const PopupMenuItem(value: 'sil', child: Text('Paylaşımımı sil')),
                if (!_benim) const PopupMenuItem(value: 's', child: Text('Uygunsuz olarak bildir')),
                if (!_benim && Sunucu.yonetici.value)
                  const PopupMenuItem(
                    value: 'yonetici',
                    child: Row(children: [
                      Icon(Icons.shield, size: 18, color: Color(0xFFE4002B)),
                      SizedBox(width: 8),
                      Text('Kaldır (yönetici)', style: TextStyle(color: Color(0xFFE4002B))),
                    ]),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class HatEtiketi extends StatelessWidget {
  final String hat;
  const HatEtiketi(this.hat, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFC107), borderRadius: BorderRadius.circular(6)),
        child: Text(hat, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.black, fontSize: 13)),
      );
}

/// Ortak: yazma kutusu (isteğe bağlı hat seçimiyle). Göndermeden önce giriş ister.
class _Yazici extends StatefulWidget {
  final String ipucu;
  final String dugme;
  final bool hatSecilsin;
  final Future<void> Function(String metin, String? hat) gonder;
  const _Yazici({required this.ipucu, required this.dugme, required this.gonder, this.hatSecilsin = true});
  @override
  State<_Yazici> createState() => _YaziciState();
}

class _YaziciState extends State<_Yazici> {
  final _c = TextEditingController();
  String? _hat;
  bool _bekle = false;
  String? _hata;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _gonder() async {
    final h = Sunucu.metinKontrol(_c.text);
    if (h != null) { setState(() => _hata = h); return; }
    if (!await girisGerekli(context)) return;
    setState(() { _bekle = true; _hata = null; });
    try {
      await widget.gonder(_c.text, _hat);
      _c.clear();
      if (mounted) {
        FocusScope.of(context).unfocus();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paylaşıldı.')));
      }
    } on ArgumentError catch (e) {
      setState(() => _hata = '${e.message}');
    } on SunucuHatasi catch (e) {
      setState(() => _hata = e.mesaj);
    } catch (e) {
      setState(() => _hata = 'Gönderilemedi, internetini kontrol et.');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _c,
            maxLength: 280,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(hintText: widget.ipucu),
          ),
          Row(children: [
            if (widget.hatSecilsin)
              TextButton.icon(
                onPressed: () async {
                  final s = await hatNoSec(context);
                  if (s != null) setState(() => _hat = s);
                },
                icon: const Icon(Icons.directions_bus, size: 18),
                label: Text(_hat == null ? 'Hat ekle' : 'Hat $_hat'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: _bekle ? null : _gonder,
              child: _bekle
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.dugme),
            ),
          ]),
          if (_hata != null)
            Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
          const Text('Paylaşımlar yayınlanmadan önce otomatik denetlenir.', style: TextStyle(fontSize: 11)),
        ]),
      ),
    );
  }
}

/// Liste yükleme kalıbı: çek, yenile, 60 sn'de bir ve il değişince tazele.
mixin _Yukleyici<T extends StatefulWidget> on State<T> {
  List<Gonderi>? veri;
  String? hata;
  Timer? _t;
  Future<List<Gonderi>> cek();

  Future<void> yenile() async {
    try {
      final l = await cek();
      if (mounted) setState(() { veri = l; hata = null; });
    } catch (e) {
      if (mounted) setState(() => hata = 'Yüklenemedi. Aşağı çekerek tekrar dene.');
    }
  }

  void _ilDegisti() {
    if (mounted) setState(() => veri = null);
    yenile();
  }

  @override
  void initState() {
    super.initState();
    yenile();
    Sehirler.secili.addListener(_ilDegisti);
    _t = Timer.periodic(const Duration(seconds: 60), (_) => yenile());
  }

  @override
  void dispose() {
    Sehirler.secili.removeListener(_ilDegisti);
    _t?.cancel();
    super.dispose();
  }
}

// ───────────── Anlık durum + doluluk bildirimi (son 20 dakika) ─────────────
class _Akis extends StatefulWidget {
  const _Akis();
  @override
  State<_Akis> createState() => _AkisState();
}

class _AkisState extends State<_Akis> with _Yukleyici<_Akis> {
  String? _filtre;

  @override
  Future<List<Gonderi>> cek() =>
      Sunucu.liste(turler: ['durum', 'doluluk'], hat: _filtre, son: const Duration(minutes: 20));

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: yenile,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () async {
            if (await dolulukBildir(context) != null) yenile();
          },
          icon: const Icon(Icons.groups),
          label: const Text('Otobüsteyim: doluluğu bildir'),
        ),
        const SizedBox(height: 8),
        _Yazici(
          ipucu: 'Ne oluyor? ör. "110 bugün çok dolu", "Zafer\'de trafik var"',
          dugme: 'Paylaş',
          gonder: (m, h) async {
            if (h == null) {
              await Sunucu.gonder(tur: 'durum', metin: m);
            } else {
              // Bir hat hakkında paylaşım: önce otobüste olduğunu konumla doğrula
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('$h otobüsünde olduğun doğrulanıyor… en fazla 25 saniye.'),
                  duration: const Duration(seconds: 40)));
              try {
                final iz = await hareketIzi();
                await Sunucu.gonder(tur: 'durum', metin: m, hat: h, iz: iz);
              } finally {
                if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
              }
            }
            await yenile();
          },
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Hat eklersen, o otobüste olduğun konumunla doğrulanır (otobüs hareket halindeyken). Konumun kaydedilmez.',
              style: TextStyle(fontSize: 12)),
        ),
        Row(children: [
          const Text('Son 20 dakika', style: TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          TextButton.icon(
            onPressed: () async {
              final s = await hatNoSec(context, baslik: 'Hangi hat?');
              setState(() { _filtre = s; veri = null; });
              yenile();
            },
            icon: const Icon(Icons.filter_list, size: 18),
            label: Text(_filtre == null ? 'Tüm hatlar' : 'Hat $_filtre'),
          ),
          if (_filtre != null)
            IconButton(
              onPressed: () { setState(() { _filtre = null; veri = null; }); yenile(); },
              icon: const Icon(Icons.close, size: 18),
            ),
        ]),
        if (hata != null) Text(hata!),
        if (veri == null && hata == null)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (veri != null && veri!.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('Son 20 dakikada paylaşım yok. İlk sen yaz!')),
        for (final g in veri ?? const <Gonderi>[])
          g.tur == 'doluluk'
              ? Card(
                  child: ListTile(
                    dense: true,
                    leading: g.hat == null ? null : HatEtiketi(g.hat!),
                    title: Text(dolulukAdlari[(g.deger ?? 1).clamp(1, 4)],
                        style: TextStyle(fontWeight: FontWeight.w800, color: dolulukRenkleri[(g.deger ?? 1).clamp(1, 4)])),
                    subtitle: Text('${g.takmaAd} · ${g.dogrulandi ? 'konumla doğrulandı ✓' : 'doğrulanamadı'}'),
                    trailing: Text(once(g.zaman), style: const TextStyle(fontSize: 12)),
                  ),
                )
              : _Kart(g, silindi: yenile),
      ]),
    );
  }
}

// ───────────── Soru-cevap ─────────────
class _SoruCevap extends StatefulWidget {
  const _SoruCevap();
  @override
  State<_SoruCevap> createState() => _SoruCevapState();
}

class _SoruCevapState extends State<_SoruCevap> with _Yukleyici<_SoruCevap> {
  @override
  Future<List<Gonderi>> cek() => Sunucu.liste(turler: ['soru'], limit: 50);

  void _ac(Gonderi soru) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .85, child: _Cevaplar(soru)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: yenile,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        _Yazici(
          ipucu: 'Sorunu yaz: ör. "Otogara nasıl gidilir?"',
          dugme: 'Sor',
          gonder: (m, h) async {
            await Sunucu.gonder(tur: 'soru', metin: m, hat: h);
            await yenile();
          },
        ),
        if (hata != null) Text(hata!),
        if (veri == null && hata == null)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (veri != null && veri!.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Henüz soru yok.')),
        for (final g in veri ?? const <Gonderi>[])
          _Kart(g,
              silindi: yenile,
              onTap: () => _ac(g),
              alt: const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Cevapları gör / cevap yaz →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              )),
      ]),
    );
  }
}

class _Cevaplar extends StatefulWidget {
  final Gonderi soru;
  const _Cevaplar(this.soru);
  @override
  State<_Cevaplar> createState() => _CevaplarState();
}

class _CevaplarState extends State<_Cevaplar> with _Yukleyici<_Cevaplar> {
  @override
  Future<List<Gonderi>> cek() async =>
      (await Sunucu.liste(turler: ['cevap'], ustId: widget.soru.id, limit: 100)).reversed.toList();

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      _Kart(widget.soru, silindi: () => Navigator.pop(context)),
      const SizedBox(height: 8),
      Text('Cevaplar', style: Theme.of(context).textTheme.titleMedium),
      if (hata != null) Text(hata!),
      if (veri != null && veri!.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Henüz cevap yok.')),
      for (final g in veri ?? const <Gonderi>[]) _Kart(g, silindi: yenile),
      _Yazici(
        ipucu: 'Cevabını yaz: ör. "Zafer\'den 74\'e bin"',
        dugme: 'Cevapla',
        gonder: (m, h) async {
          await Sunucu.gonder(tur: 'cevap', metin: m, hat: h, ustId: widget.soru.id);
          await yenile();
        },
      ),
    ]);
  }
}

// ───────────── Hat puanları ─────────────
class _Puanlar extends StatefulWidget {
  const _Puanlar();
  @override
  State<_Puanlar> createState() => _PuanlarState();
}

class _PuanlarState extends State<_Puanlar> with _Yukleyici<_Puanlar> {
  String? _hat;
  int _puan = 0;

  @override
  Future<List<Gonderi>> cek() async =>
      _hat == null ? <Gonderi>[] : Sunucu.liste(turler: ['puan'], hat: _hat!, limit: 100);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = veri ?? const <Gonderi>[];
    final ort = l.isEmpty ? null : l.map((g) => g.deger ?? 0).reduce((a, b) => a + b) / l.length;
    return RefreshIndicator(
      onRefresh: yenile,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.directions_bus),
            title: Text(_hat == null ? 'Hat seç' : 'Hat $_hat'),
            subtitle: _hat != null && Sehirler.secili.value.veriVar ? Text(Veri.hatAdi(_hat!)) : null,
            trailing: const Icon(Icons.search),
            onTap: () async {
              final s = await hatNoSec(context, baslik: 'Hangi hatı puanlayacaksın?');
              if (s != null) {
                setState(() { _hat = s; veri = null; });
                yenile();
              }
            },
          ),
        ),
        if (_hat != null) ...[
          Row(children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                iconSize: 34,
                onPressed: () => setState(() => _puan = i),
                icon: Icon(i <= _puan ? Icons.star : Icons.star_border, color: const Color(0xFFE8A100)),
              ),
          ]),
          _Yazici(
            ipucu: 'Bu hatla ilgili yorumun (şoför, temizlik, sefer saatleri…)',
            dugme: 'Puanla',
            hatSecilsin: false,
            gonder: (m, _) async {
              if (_puan == 0) throw ArgumentError('Önce yıldızlarla puan ver.');
              await Sunucu.gonder(tur: 'puan', metin: m, hat: _hat!, deger: _puan);
              setState(() => _puan = 0);
              await yenile();
            },
          ),
          const SizedBox(height: 8),
          Text(ort == null ? 'Bu hatta henüz puan yok.' : '${ort.toStringAsFixed(1)} / 5 · ${l.length} değerlendirme',
              style: t.titleLarge),
          for (final g in l) _Kart(g, silindi: yenile),
        ],
      ]),
    );
  }
}
