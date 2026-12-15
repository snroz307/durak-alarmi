import 'dart:math';

import 'package:flutter/material.dart';

import '../sunucu.dart';
import '../veri.dart';

class YogunlukEkrani extends StatefulWidget {
  const YogunlukEkrani({super.key});
  @override
  State<YogunlukEkrani> createState() => _YogunlukEkraniState();
}

class _YogunlukEkraniState extends State<YogunlukEkrani> {
  int _gun = gunTipi(DateTime.now());
  int _saat = DateTime.now().hour;
  static const _gunler = ['Hafta içi', 'Cumartesi', 'Pazar'];
  Map<String, DolulukOzet>? _yolcu;

  @override
  void initState() {
    super.initState();
    _yolcuGetir();
  }

  Future<void> _yolcuGetir() async {
    if (!Sunucu.hazir) return;
    try {
      final m = await Sunucu.doluluklar();
      if (mounted) setState(() => _yolcu = m);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final liste = Veri.yogunluk.keys
        .map((a) => MapEntry(a, seviye(a, _gun, _saat)!))
        .where((e) => e.value.binis > 0)
        .toList()
      ..sort((a, b) => b.value.binis.compareTo(a.value.binis));
    final ilk = liste.take(30).toList();
    final enCok = ilk.isEmpty ? 1 : ilk.first.value.binis;

    final yolcu = (_yolcu ?? {}).entries.toList()..sort((a, b) => b.value.ortalama.compareTo(a.value.ortalama));
    return RefreshIndicator(onRefresh: _yolcuGetir, child: ListView(padding: const EdgeInsets.all(20), children: [
      if (yolcu.isNotEmpty) ...[
        Text('Yolcular şu an ne diyor?', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const Text('Son 45 dakikadaki doluluk bildirimleri (Topluluk sekmesinden bildirilir).', style: TextStyle(fontSize: 13)),
        for (final e in yolcu.take(10))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: SizedBox(width: 56, child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800))),
            title: Text(e.value.ad, style: TextStyle(
                fontWeight: FontWeight.w700,
                color: [Colors.grey, const Color(0xFF1F9D55), const Color(0xFFE8A100), const Color(0xFFE4002B)][e.value.ortalama.round().clamp(1, 4) - 1])),
            trailing: Text('${e.value.adet} bildirim · ${once(e.value.son)}', style: const TextStyle(fontSize: 12)),
          ),
        const Divider(height: 32),
      ],
      Text('Hangi hat yoğun?', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text(
        'Tahmin: 2025 Konyakart binişlerinin bu gün tipi ve saatteki ortalaması. '
        'Anlık sayım değildir.',
        style: TextStyle(fontSize: 13),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<int>(
            value: _gun,
            decoration: const InputDecoration(labelText: 'Gün', border: OutlineInputBorder()),
            items: [for (var i = 0; i < 3; i++) DropdownMenuItem(value: i, child: Text(_gunler[i]))],
            onChanged: (v) => setState(() => _gun = v!),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<int>(
            value: _saat,
            decoration: const InputDecoration(labelText: 'Saat', border: OutlineInputBorder()),
            items: [for (var i = 0; i < 24; i++) DropdownMenuItem(value: i, child: Text('${i.toString().padLeft(2, '0')}:00'))],
            onChanged: (v) => setState(() => _saat = v!),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      if (ilk.isEmpty) const Text('Bu saatte biniş kaydı yok.'),
      for (final e in ilk)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(width: 44, child: Text(e.key, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
          title: Text(Veri.hatAdi(e.key), maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LinearProgressIndicator(
              value: e.value.binis / enCok,
              color: e.value.renk,
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          trailing: Text('${e.value.ad}\n${e.value.binis}/sa', textAlign: TextAlign.end,
              style: TextStyle(color: e.value.renk, fontWeight: FontWeight.w700)),
          onTap: () => _profil(context, e.key),
        ),
    ]));
  }

  void _profil(BuildContext context, String ana) {
    final c = Veri.yogunluk[ana]!;
    final mx = [...c[0], ...c[1], ...c[2]].reduce(max).clamp(1, 1 << 30);
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hat $ana · ${_gunler[_gun]}', style: Theme.of(context).textTheme.titleLarge),
          Text(Veri.hatAdi(ana)),
          const SizedBox(height: 16),
          SizedBox(
            height: 160,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 24; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: max(2, 160 * c[_gun][i] / mx).toDouble(),
                    decoration: BoxDecoration(
                      color: seviye(ana, _gun, i)!.renk,
                      border: i == _saat ? Border.all(width: 2) : null,
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('00'), Text('06'), Text('12'), Text('18'), Text('23')]),
          const SizedBox(height: 8),
          Text('2025 toplam ${Veri.yillik[ana]} biniş', style: const TextStyle(fontSize: 13)),
        ]),
      ),
    );
  }
}
