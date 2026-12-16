import 'dart:math';

import 'package:flutter/material.dart';

import '../sehir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'doluluk_bildir.dart';
import 'topluluk.dart' show HatEtiketi;

const _gunler = ['Hafta içi', 'Cumartesi', 'Pazar'];
const _yolcuRengi = Color(0xFF1E63D6); // yolcu bildirimleri tahminden ayrı renkte

String _saatYaz(int dk) => '${(dk ~/ 60 % 24).toString().padLeft(2, '0')}:${(dk % 60).toString().padLeft(2, '0')}';

class YogunlukEkrani extends StatefulWidget {
  const YogunlukEkrani({super.key});
  @override
  State<YogunlukEkrani> createState() => _YogunlukEkraniState();
}

class _YogunlukEkraniState extends State<YogunlukEkrani> {
  int _gun = gunTipi(DateTime.now());
  late int _dk = _simdiDk();
  String _ara = '';
  Map<String, DolulukOzet> _yolcu = {};
  bool _yolcuYuklendi = false;
  final _saatKaydirma = ScrollController();
  final _araC = TextEditingController();

  static int _simdiDk() {
    final n = DateTime.now();
    return n.hour * 60 + (n.minute >= 30 ? 30 : 0);
  }

  @override
  void initState() {
    super.initState();
    Sehirler.secili.addListener(_yolcuGetir);
    _yolcuGetir();
    WidgetsBinding.instance.addPostFrameCallback((_) => _saatiGoster());
  }

  @override
  void dispose() {
    Sehirler.secili.removeListener(_yolcuGetir);
    _saatKaydirma.dispose();
    _araC.dispose();
    super.dispose();
  }

  void _saatiGoster() {
    if (!_saatKaydirma.hasClients) return;
    final i = _saatler.indexOf(_dk);
    if (i < 0) return;
    _saatKaydirma.jumpTo(max(0, min(_saatKaydirma.position.maxScrollExtent, i * 74.0 - 120)));
  }

  /// 05:00 – 00:30 arası yarım saatlik seçenekler
  static final _saatler = [for (var d = 5 * 60; d <= 24 * 60 + 30; d += 30) d % (24 * 60)];

  Future<void> _yolcuGetir() async {
    if (!Sunucu.hazir) return;
    try {
      final m = await Sunucu.doluluklar();
      if (mounted) setState(() { _yolcu = m; _yolcuYuklendi = true; });
    } catch (_) {
      if (mounted) setState(() => _yolcuYuklendi = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final veriVar = Sehirler.secili.value.yogunlukVar;
    final q = kucuk(_ara.trim());

    var liste = Veri.yogunluk.keys
        .map((a) => MapEntry(a, seviyeDk(a, _gun, _dk)!))
        .where((e) => q.isEmpty ? e.value.binis > 0 : (kucuk(e.key).startsWith(q) || kucuk(Veri.hatAdi(e.key)).contains(q)))
        .toList()
      ..sort((x, y) => y.value.binis.compareTo(x.value.binis));
    if (q.isEmpty) liste = liste.take(40).toList();
    final enCok = liste.isEmpty ? 1 : max(1, liste.map((e) => e.value.binis).reduce(max));
    final buclu = _dk % 60 != 0;

    return RefreshIndicator(
      onRefresh: _yolcuGetir,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        // ── Yolcular şu an ──
        Row(children: [
          Expanded(child: Text('Yolcular şu an ne diyor?', style: t.titleLarge)),
          TextButton.icon(
            onPressed: () async {
              if (await dolulukBildir(context) != null) _yolcuGetir();
            },
            icon: const Icon(Icons.add_comment_outlined, size: 18),
            label: const Text('Bildir'),
          ),
        ]),
        const Text('Son 20 dakikada otobüsteki yolcuların bildirdiği doluluk. Konumla doğrulanan bildirimler daha fazla sayılır.',
            style: TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        if (!_yolcuYuklendi)
          const LinearProgressIndicator()
        else if (_yolcu.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('Son 20 dakikada bildirim yok. Otobüsteysen ilk bildiren sen ol!'),
            ),
          )
        else
          for (final e in (_yolcu.entries.toList()..sort((a, b) => b.value.ortalama.compareTo(a.value.ortalama))).take(12))
            Card(
              child: ListTile(
                leading: HatEtiketi(e.key),
                title: Text(e.value.ad,
                    style: TextStyle(fontWeight: FontWeight.w800, color: dolulukRenkleri[e.value.ortalama.round().clamp(1, 4)])),
                subtitle: Text('${e.value.adet} bildirim (${e.value.dogrulanan} doğrulanmış) · ${once(e.value.son)}'),
                onTap: veriVar && Veri.yogunluk.containsKey(e.key) ? () => _profil(context, e.key) : null,
              ),
            ),
        const Divider(height: 36),

        // ── Tahmini yoğunluk ──
        if (!veriVar)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${Sehirler.secili.value.ad} için geçmiş yolcu verisi henüz yok, bu yüzden tahmin gösteremiyoruz. '
                'Yukarıdaki yolcu bildirimleri anlık durumu gösterir.',
              ),
            ),
          )
        else ...[
          Text('Hangi hat yoğun?', style: t.headlineMedium),
          const SizedBox(height: 4),
          const Text('Tahmin: 2025 Konyakart binişlerinin bu gün tipi ve saatteki ortalaması. Anlık sayım değildir.',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Hat ara: 110, Sille, Meram…',
              suffixIcon: _ara.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _araC.clear();
                        setState(() => _ara = '');
                      },
                    ),
            ),
            controller: _araC,
            onChanged: (v) => setState(() => _ara = v),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (var i = 0; i < 3; i++) ButtonSegment(value: i, label: Text(_gunler[i]))],
            selected: {_gun},
            onSelectionChanged: (s) => setState(() => _gun = s.first),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(controller: _saatKaydirma, scrollDirection: Axis.horizontal, children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  avatar: const Icon(Icons.schedule, size: 16),
                  label: const Text('Şimdi'),
                  onPressed: () {
                    setState(() { _dk = _simdiDk(); _gun = gunTipi(DateTime.now()); });
                    _saatiGoster();
                  },
                ),
              ),
              for (final d in _saatler)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_saatYaz(d)),
                    selected: d == _dk,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _dk = d),
                  ),
                ),
            ]),
          ),
          if (buclu)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Buçuklu saatler iki saatin ortalamasıyla tahmin edilir.', style: TextStyle(fontSize: 12)),
            ),
          const SizedBox(height: 8),
          if (liste.isEmpty) Text(q.isEmpty ? 'Bu saatte biniş kaydı yok.' : 'Aramana uyan hat yok.'),
          for (final e in liste)
            Card(
              child: ListTile(
                onTap: () => _profil(context, e.key),
                leading: SizedBox(
                  width: 46,
                  child: Text(e.key, style: t.titleLarge, textAlign: TextAlign.center),
                ),
                title: Text(
                  Veri.hatAdi(e.key),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Veri.adVar(e.key) ? null : const TextStyle(fontStyle: FontStyle.italic, fontSize: 13),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LinearProgressIndicator(
                      value: e.value.binis / enCok,
                      color: e.value.renk,
                      minHeight: 9,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    if (_yolcu[e.key] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Yolcular şu an: ${_yolcu[e.key]!.ad}',
                            style: const TextStyle(color: _yolcuRengi, fontWeight: FontWeight.w700, fontSize: 12)),
                      ),
                  ]),
                ),
                trailing: Text('${e.value.ad}\n${buclu ? '~' : ''}${e.value.binis}/sa',
                    textAlign: TextAlign.end, style: TextStyle(color: e.value.renk, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ]),
    );
  }

  void _profil(BuildContext context, String ana) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _HatProfili(ana: ana, gun: _gun, saat: (_dk ~/ 60) % 24, yolcu: _yolcu[ana]),
    );
  }
}

/// Bir hattın 24 saatlik grafiği. Çubuğa dokununca (ya da parmağını kaydırınca) o saatin bilgisi görünür.
class _HatProfili extends StatefulWidget {
  final String ana;
  final int gun;
  final int saat;
  final DolulukOzet? yolcu;
  const _HatProfili({required this.ana, required this.gun, required this.saat, this.yolcu});
  @override
  State<_HatProfili> createState() => _HatProfiliState();
}

class _HatProfiliState extends State<_HatProfili> {
  late int _gun = widget.gun;
  late int _secili = widget.saat;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Veri.yogunluk[widget.ana]!;
    final mx = max(1, [...c[0], ...c[1], ...c[2]].reduce(max));
    final sv = seviye(widget.ana, _gun, _secili)!;
    final simdi = DateTime.now().hour;
    const yukseklik = 170.0;

    void sec(double x, double genislik) {
      final i = (x / genislik * 24).floor().clamp(0, 23);
      if (i != _secili) setState(() => _secili = i);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          HatEtiketi(widget.ana),
          const SizedBox(width: 10),
          Expanded(
            child: Text(Veri.hatAdi(widget.ana), style: t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ]),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [for (var i = 0; i < 3; i++) ButtonSegment(value: i, label: Text(_gunler[i]))],
          selected: {_gun},
          onSelectionChanged: (s) => setState(() => _gun = s.first),
        ),
        const SizedBox(height: 14),
        // Seçili saatin bilgi kutusu
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: sv.renk.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sv.renk.withValues(alpha: 0.5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_saatYaz(_secili * 60)} – ${_saatYaz(((_secili + 1) % 24) * 60)}', style: t.titleLarge),
            Text('${sv.ad} · saatte ortalama ${sv.binis} biniş (${_gunler[_gun].toLowerCase()})',
                style: TextStyle(color: sv.renk, fontWeight: FontWeight.w700)),
          ]),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, k) {
          final w = k.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => sec(d.localPosition.dx, w),
            onHorizontalDragUpdate: (d) => sec(d.localPosition.dx, w),
            child: SizedBox(
              height: yukseklik,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < 24; i++)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: max(3.0, yukseklik * c[_gun][i] / mx),
                      decoration: BoxDecoration(
                        color: seviye(widget.ana, _gun, i)!.renk.withValues(alpha: i == _secili ? 1 : 0.55),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        border: i == _secili ? Border.all(width: 2, color: Theme.of(context).colorScheme.onSurface) : null,
                      ),
                    ),
                  ),
              ]),
            ),
          );
        }),
        const SizedBox(height: 4),
        Row(children: [
          for (var i = 0; i < 24; i++)
            Expanded(
              child: Text(
                i % 3 == 0 ? i.toString().padLeft(2, '0') : '',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: i == simdi ? FontWeight.w900 : FontWeight.w400),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        const Text('Çubuğa dokun ya da parmağını kaydır: o saatin yoğunluğu yukarıda görünür.', style: TextStyle(fontSize: 12)),
        if (widget.yolcu != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.groups, color: _yolcuRengi, size: 20),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Yolcular şu an: ${widget.yolcu!.ad} (${widget.yolcu!.adet} bildirim, ${once(widget.yolcu!.son)})',
                style: const TextStyle(color: _yolcuRengi, fontWeight: FontWeight.w700),
              ),
            ),
          ]),
        ],
        const SizedBox(height: 8),
        Text('2025 toplam ${Veri.yillik[widget.ana]} biniş', style: const TextStyle(fontSize: 12)),
      ]),
    );
  }
}
