import 'dart:math';

import 'package:flutter/material.dart';

import '../sehir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'doluluk_bildir.dart';
import 'topluluk.dart' show HatEtiketi;

const _gunler = ['Hafta içi', 'Cumartesi', 'Pazar'];
const _yolcuRengi = Color(0xFF1E63D6); // yolcu bildirimleri tahminden ayrı renkte
const _enAzBildirim = 3; // bir saatin tahmin sayılması için en az bildirim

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
  // Verisi olmayan şehirler: yolcu bildirimlerinden biriken tahmin
  List<YolcuIstatistik>? _ist;
  String? _istAnahtar;
  bool _istHata = false;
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

  Future<void> _istatistikGetir() async {
    final il = Sehirler.secili.value;
    if (il.yogunlukVar || !Sunucu.hazir) return;
    final anahtar = '${il.kod}-$_gun';
    if (_istAnahtar == anahtar && _ist != null) return;
    // setState gerekmez: çağıran yer zaten yeniden çizim tetikliyor (initState / seçim değişikliği)
    _istAnahtar = anahtar;
    _ist = null;
    _istHata = false;
    try {
      final l = await Sunucu.yolcuIstatistik(_gun);
      if (mounted && _istAnahtar == anahtar) setState(() => _ist = l);
    } catch (_) {
      if (mounted && _istAnahtar == anahtar) setState(() { _ist = const []; _istHata = true; });
    }
  }

  Future<void> _yolcuGetir() async {
    _istatistikGetir();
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

    // Yoğunluk tahmini yalnızca verisi olan şehirde (Konya) hesaplanır; diğer şehirlerde liste boş kalır
    var liste = [
      if (veriVar)
        for (final a in Veri.yogunluk.keys)
          if (seviyeDk(a, _gun, _dk) case final sv?) MapEntry(a, sv),
    ]
        .where((e) => q.isEmpty ? e.value.binis > 0 : (kucuk(e.key).startsWith(q) || kucuk(Veri.hatAdi(e.key)).contains(q)))
        .toList()
      ..sort((x, y) => y.value.binis.compareTo(x.value.binis));
    if (q.isEmpty) liste = liste.take(40).toList();
    final enCok = liste.isEmpty ? 1 : max(1, liste.map((e) => e.value.binis).reduce(max));
    final buclu = _dk % 60 != 0;

    return RefreshIndicator(
      onRefresh: () { _istAnahtar = null; Sunucu.istatistikTazele(); return _yolcuGetir(); },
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
          ..._yolcuTahmini(context, t, buclu)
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
          ..._zamanSecici(buclu),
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


  /// Gün tipi ve yarım saat seçimi (Konya tahmini ve yolcu tahmini ortak kullanır).
  List<Widget> _zamanSecici(bool buclu) => [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (var i = 0; i < 3; i++) ButtonSegment(value: i, label: Text(_gunler[i]))],
            selected: {_gun},
            onSelectionChanged: (s) {
              setState(() => _gun = s.first);
              _istatistikGetir();
            },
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
                    _istatistikGetir();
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
      ];

  /// Verisi olmayan şehirler: yolcuların bildirimlerinden oluşan yoğunluk tahmini.
  List<Widget> _yolcuTahmini(BuildContext context, TextTheme t, bool buclu) {
    final il = Sehirler.secili.value.ad;
    final saat = (_dk ~/ 60) % 24;
    final l = _ist;
    final buSaat = (l ?? const <YolcuIstatistik>[]).where((e) => e.saat == saat && e.adet >= _enAzBildirim).toList()
      ..sort((a, b) => b.ortalama.compareTo(a.ortalama));
    final toplam = (l ?? const <YolcuIstatistik>[]).fold<int>(0, (s, e) => s + e.adet);
    final gunAdi = _gunler[_gun].toLowerCase();
    return [
      Text('Hangi hat yoğun?', style: t.headlineMedium),
      const SizedBox(height: 4),
      Text(
        '$il için tahminler yolcuların gönderdiği doluluk bildirimlerinden oluşuyor. '
        'Ne kadar çok kişi bildirirse tahmin o kadar doğru olur.',
        style: const TextStyle(fontSize: 13),
      ),
      const SizedBox(height: 12),
      ..._zamanSecici(buclu),
      const SizedBox(height: 10),
      if (l == null)
        const LinearProgressIndicator()
      else if (buSaat.isEmpty)
        Card(
          color: const Color(0xFFFFF8E1),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Bu saat için henüz yeterli bildirim yok',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 6),
              Text(
                _istHata
                    ? 'Bildirimler şu an alınamadı. İnternetini kontrol edip aşağı çekerek yenile.'
                    : 'Otobüsteysen bindiğin hattın ne kadar dolu olduğunu bize bildir. '
                        'Bildirimler biriktikçe $il\'de de "bu saatte bu hat genelde dolu" tahmini burada oluşacak. '
                        '${toplam > 0 ? 'Şu ana kadar $il\'de $gunAdi günleri için $toplam bildirim toplandı.' : 'İlk bildiren sen ol!'}',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1A1A1A),
                  foregroundColor: const Color(0xFFFFC107),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () async {
                  if (await dolulukBildir(context) != null) {
                    _istAnahtar = null; Sunucu.istatistikTazele();
                    _yolcuGetir();
                  }
                },
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('Yoğunluğu bildir'),
              ),
            ]),
          ),
        )
      else ...[
        Text('${_saatYaz(saat * 60)} – ${_saatYaz((saat + 1) * 60)} arası, $gunAdi günleri',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final e in buSaat)
          Card(
            child: ListTile(
              onTap: () => _yolcuProfili(context, e.hat),
              leading: SizedBox(width: 46, child: Text(e.hat, style: t.titleLarge, textAlign: TextAlign.center)),
              title: Text(Veri.adVar(e.hat) ? Veri.hatAdi(e.hat) : 'Hat ${e.hat}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LinearProgressIndicator(
                    value: e.ortalama / 4,
                    color: dolulukRenkleri[e.ortalama.round().clamp(1, 4)],
                    minHeight: 9,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  const SizedBox(height: 4),
                  Text('${e.adet} yolcu bildirimi${e.dogrulanan > 0 ? ' (${e.dogrulanan} doğrulanmış)' : ''}',
                      style: const TextStyle(fontSize: 12)),
                  if (_yolcu[e.hat] != null)
                    Text('Yolcular şu an: ${_yolcu[e.hat]!.ad}',
                        style: const TextStyle(color: _yolcuRengi, fontWeight: FontWeight.w700, fontSize: 12)),
                ]),
              ),
              trailing: Text(e.ad,
                  style: TextStyle(color: dolulukRenkleri[e.ortalama.round().clamp(1, 4)], fontWeight: FontWeight.w800)),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            if (await dolulukBildir(context) != null) {
              _istAnahtar = null; Sunucu.istatistikTazele();
              _yolcuGetir();
            }
          },
          icon: const Icon(Icons.add_comment_outlined),
          label: const Text('Sen de bildir, tahmin güçlensin'),
        ),
      ],
    ];
  }

  /// Bir hattın gün boyu yolcu bildirimleri (saat saat).
  void _yolcuProfili(BuildContext context, String hat) {
    final l = (_ist ?? const <YolcuIstatistik>[]).where((e) => e.hat == hat).toList();
    final saatler = {for (final e in l) e.saat: e};
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hat $hat · ${_gunler[_gun]}', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Yolcu bildirimlerinin saat saat ortalaması. Soluk çubuklar henüz az bildirim olan saatler.',
              style: TextStyle(fontSize: 12.5)),
          const SizedBox(height: 16),
          SizedBox(
            height: 150,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var s = 5; s < 24; s++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: saatler[s] == null ? 3 : 120 * saatler[s]!.ortalama / 4,
                        decoration: BoxDecoration(
                          color: saatler[s] == null
                              ? Colors.grey.shade300
                              : dolulukRenkleri[saatler[s]!.ortalama.round().clamp(1, 4)]
                                  .withValues(alpha: saatler[s]!.adet >= _enAzBildirim ? 1 : 0.35),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(s % 3 == 0 ? '$s' : '', style: const TextStyle(fontSize: 10)),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('Toplam ${l.fold<int>(0, (t, e) => t + e.adet)} bildirim', style: const TextStyle(fontSize: 12.5)),
        ]),
      ),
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
