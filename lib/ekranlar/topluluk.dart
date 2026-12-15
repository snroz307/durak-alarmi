import 'dart:async';

import 'package:flutter/material.dart';

import '../sunucu.dart';
import '../veri.dart';
import 'secici.dart';

/// Topluluk: anlık durum paylaşımları, soru-cevap ve hat puanları (Supabase).
class ToplulukEkrani extends StatefulWidget {
  const ToplulukEkrani({super.key});
  @override
  State<ToplulukEkrani> createState() => _ToplulukEkraniState();
}

class _ToplulukEkraniState extends State<ToplulukEkrani> {
  int _bolum = 0; // 0 akış, 1 soru-cevap, 2 puanlar
  String _ad = '';

  @override
  void initState() {
    super.initState();
    Sunucu.kimlik().then((k) { if (mounted) setState(() => _ad = k.$1); });
  }

  Future<void> _adDegistir() async {
    final c = TextEditingController(text: _ad);
    final yeni = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Takma adın'),
        content: TextField(
          controller: c,
          maxLength: 24,
          decoration: const InputDecoration(hintText: 'ör. SelçukluYolcusu'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
    if (yeni != null) {
      await Sunucu.takmaAdKaydet(yeni);
      setState(() => _ad = yeni.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!Sunucu.hazir) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        Text('Topluluk', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        const Text('Topluluk sunucusu henüz ayarlanmadı. README.md dosyasındaki "Topluluk sunucusu (Supabase)" '
            'adımlarını yapıp lib/sunucu_ayar.dart dosyasına proje adresini ve anahtarını yaz.'),
      ]);
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Row(children: [
          Expanded(child: Text('Topluluk', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800))),
          TextButton.icon(
            onPressed: _adDegistir,
            icon: const Icon(Icons.person_outline),
            label: Text(_ad.isEmpty ? 'Takma ad seç' : _ad),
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
  const _Kart(this.g, {this.onTap, this.alt});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (g.hat != null) _HatEtiket(g.hat!),
                  Text(g.takmaAd, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(once(g.zaman), style: const TextStyle(fontSize: 12)),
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
              onSelected: (_) async {
                await Sunucu.sikayet(g.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Teşekkürler, bildirildi. 3 şikâyet alan gönderi gizlenir.')));
                }
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 's', child: Text('Uygunsuz olarak bildir'))],
            ),
          ]),
        ),
      ),
    );
  }
}

class _HatEtiket extends StatelessWidget {
  final String hat;
  const _HatEtiket(this.hat);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFC107), borderRadius: BorderRadius.circular(6)),
        child: Text(hat, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.black, fontSize: 13)),
      );
}

/// Ortak: yazma kutusu (isteğe bağlı hat seçimiyle).
class _Yazici extends StatefulWidget {
  final String ipucu;
  final String dugme;
  final bool hatSecilsin;
  final Future<void> Function(String metin, Hat? hat) gonder;
  const _Yazici({required this.ipucu, required this.dugme, required this.gonder, this.hatSecilsin = true});
  @override
  State<_Yazici> createState() => _YaziciState();
}

class _YaziciState extends State<_Yazici> {
  final _c = TextEditingController();
  Hat? _hat;
  bool _bekle = false;
  String? _hata;

  Future<void> _gonder() async {
    final h = Sunucu.metinKontrol(_c.text);
    if (h != null) { setState(() => _hata = h); return; }
    setState(() { _bekle = true; _hata = null; });
    try {
      await widget.gonder(_c.text, _hat);
      _c.clear();
      if (mounted) FocusScope.of(context).unfocus();
    } on ArgumentError catch (e) {
      setState(() => _hata = '${e.message}');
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
            decoration: InputDecoration(hintText: widget.ipucu, border: const OutlineInputBorder()),
          ),
          Row(children: [
            if (widget.hatSecilsin)
              TextButton.icon(
                onPressed: () async {
                  final s = await hatSec(context);
                  if (s != null) setState(() => _hat = s);
                },
                icon: const Icon(Icons.directions_bus, size: 18),
                label: Text(_hat == null ? 'Hat ekle' : _hat!.id),
              ),
            const Spacer(),
            FilledButton(onPressed: _bekle ? null : _gonder, child: Text(_bekle ? '…' : widget.dugme)),
          ]),
          if (_hata != null) Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
      ),
    );
  }
}

/// Liste yükleme kalıbı: çek, yenile, 60 sn'de bir tazele.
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

  @override
  void initState() {
    super.initState();
    yenile();
    _t = Timer.periodic(const Duration(seconds: 60), (_) => yenile());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}

// ───────────── Anlık durum + doluluk bildirimi ─────────────
class _Akis extends StatefulWidget {
  const _Akis();
  @override
  State<_Akis> createState() => _AkisState();
}

class _AkisState extends State<_Akis> with _Yukleyici<_Akis> {
  Hat? _filtre;

  @override
  Future<List<Gonderi>> cek() => Sunucu.liste(
      turler: ['durum', 'doluluk'], hat: _filtre?.id, son: const Duration(hours: 24));

  Future<void> _dolulukBildir() async {
    final hat = await hatSec(context);
    if (hat == null || !mounted) return;
    final deger = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('${hat.id} şu an ne kadar dolu?', style: Theme.of(context).textTheme.titleLarge),
          ),
          for (var i = 1; i <= 4; i++)
            ListTile(
              leading: Icon(Icons.people, color: [Colors.grey, Colors.green, Colors.orange, Colors.red][i - 1]),
              title: Text(dolulukAdlari[i]),
              onTap: () => Navigator.pop(context, i),
            ),
        ]),
      ),
    );
    if (deger == null) return;
    try {
      await Sunucu.gonder(tur: 'doluluk', hat: hat.id, deger: deger, metin: '');
      yenile();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Teşekkürler! ${hat.id}: ${dolulukAdlari[deger]} olarak bildirildi.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gönderilemedi, internetini kontrol et.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: yenile,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _dolulukBildir,
          icon: const Icon(Icons.groups),
          label: const Text('Bindiğin otobüsün doluluğunu bildir'),
        ),
        const SizedBox(height: 8),
        _Yazici(
          ipucu: 'Ne oluyor? ör. "110 bugün çok dolu", "Zafer\'de trafik var"',
          dugme: 'Paylaş',
          gonder: (m, h) async { await Sunucu.gonder(tur: 'durum', metin: m, hat: h?.id); await yenile(); },
        ),
        Row(children: [
          const Text('Son 24 saat'),
          const Spacer(),
          TextButton.icon(
            onPressed: () async {
              final s = await hatSec(context);
              setState(() => _filtre = s);
              yenile();
            },
            icon: const Icon(Icons.filter_list, size: 18),
            label: Text(_filtre == null ? 'Tüm hatlar' : _filtre!.id),
          ),
          if (_filtre != null)
            IconButton(onPressed: () { setState(() => _filtre = null); yenile(); }, icon: const Icon(Icons.close, size: 18)),
        ]),
        if (hata != null) Text(hata!),
        if (veri == null && hata == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (veri != null && veri!.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Henüz paylaşım yok. İlk sen yaz!')),
        for (final g in veri ?? const <Gonderi>[])
          g.tur == 'doluluk'
              ? ListTile(
                  dense: true,
                  leading: g.hat == null ? null : _HatEtiket(g.hat!),
                  title: Text('${g.takmaAd}: ${dolulukAdlari[(g.deger ?? 1).clamp(1, 4)]}'),
                  trailing: Text(once(g.zaman), style: const TextStyle(fontSize: 12)),
                )
              : _Kart(g),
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
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(height: MediaQuery.of(context).size.height * .85, child: _Cevaplar(soru)),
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
          gonder: (m, h) async { await Sunucu.gonder(tur: 'soru', metin: m, hat: h?.id); await yenile(); },
        ),
        if (hata != null) Text(hata!),
        if (veri == null && hata == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (veri != null && veri!.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Henüz soru yok.')),
        for (final g in veri ?? const <Gonderi>[])
          _Kart(g, onTap: () => _ac(g), alt: const Padding(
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
      _Kart(widget.soru),
      const SizedBox(height: 8),
      Text('Cevaplar', style: Theme.of(context).textTheme.titleMedium),
      if (hata != null) Text(hata!),
      if (veri != null && veri!.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Henüz cevap yok.')),
      for (final g in veri ?? const <Gonderi>[]) _Kart(g),
      _Yazici(
        ipucu: 'Cevabını yaz: ör. "Zafer\'den 74-A\'ya bin"',
        dugme: 'Cevapla',
        hatSecilsin: true,
        gonder: (m, h) async {
          await Sunucu.gonder(tur: 'cevap', metin: m, hat: h?.id, ustId: widget.soru.id);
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
  Hat? _hat;
  int _puan = 0;

  @override
  Future<List<Gonderi>> cek() async =>
      _hat == null ? <Gonderi>[] : Sunucu.liste(turler: ['puan'], hat: _hat!.id, limit: 100);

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
            title: Text(_hat == null ? 'Hat seç' : '${_hat!.id} · ${_hat!.ad}'),
            trailing: const Icon(Icons.search),
            onTap: () async {
              final s = await hatSec(context);
              if (s != null) { setState(() { _hat = s; veri = null; }); yenile(); }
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
              await Sunucu.gonder(tur: 'puan', metin: m, hat: _hat!.id, deger: _puan);
              setState(() => _puan = 0);
              await yenile();
            },
          ),
          const SizedBox(height: 8),
          Text(ort == null ? 'Bu hatta henüz puan yok.' : '${ort.toStringAsFixed(1)} / 5 · ${l.length} değerlendirme',
              style: t.titleLarge),
          for (final g in l) _Kart(g),
        ],
      ]),
    );
  }
}
