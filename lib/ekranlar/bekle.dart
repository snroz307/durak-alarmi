import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../alarm.dart';
import '../atus.dart';
import '../bekleme.dart';
import '../izmir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'kitle.dart';
import 'secici.dart';
import 'uyari_secici.dart';

/// "Otobüsümü bekliyorum": duraktayken otobüs yaklaşınca alarm.
class BekleEkrani extends StatefulWidget {
  const BekleEkrani({super.key});
  @override
  State<BekleEkrani> createState() => _BekleEkraniState();
}

class _BekleEkraniState extends State<BekleEkrani> {
  Durak? _durak;
  List<Gelen>? _liste;
  bool _yukleniyor = false;
  String? _mesaj;
  String? _hat, _yon;
  int _esik = 5;
  UyariTuru _tur = UyariTuru.sesVeTitresim;
  Timer? _yenile;
  Map<String, DolulukOzet> _yolcu = {};

  @override
  void initState() {
    super.initState();
    UyariSecici.oku().then((t) { if (mounted) setState(() => _tur = t); });
    // Ekran açıkken liste 30 sn'de bir tazelensin
    _yenile = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_durak != null && Bekleme.durum.value == null) _getir();
    });
  }

  @override
  void dispose() {
    _yenile?.cancel();
    super.dispose();
  }

  Future<void> _getir() async {
    final d = _durak;
    if (d == null) return;
    setState(() { _yukleniyor = true; _mesaj = null; });
    try {
      final l = await canliGelenler(d.kod);
      if (Sunucu.hazir) {
        try { _yolcu = await Sunucu.doluluklar(); } catch (_) {}
      }
      if (!mounted || _durak != d) return;
      setState(() {
        _liste = l;
        if (l.isEmpty) _mesaj = 'Şu an bu duraktan geçecek otobüs görünmüyor.';
      });
    } catch (e) {
      if (mounted) setState(() => _mesaj = '$canliKaynakAdi verisine ulaşılamadı. İnternet bağlantını kontrol et.\n($e)');
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  void _durakSecildi(Durak d) {
    setState(() { _durak = d; _liste = null; _hat = null; _yon = null; });
    _getir();
  }

  Future<void> _yakinDurak() async {
    final hata = await Alarm.izinler();
    if (hata != null) { setState(() => _mesaj = hata); return; }
    setState(() => _mesaj = 'Konum alınıyor…');
    final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
    Durak? en;
    var bd = double.infinity;
    for (final d in Veri.duraklar.values) {
      final m = mesafe(p.latitude, p.longitude, d.lat, d.lng);
      if (m < bd) { bd = m; en = d; }
    }
    if (en != null && mounted) {
      _durakSecildi(en);
      setState(() => _mesaj = 'Sana en yakın durak: ${en!.ad} (${mesafeYaz(bd)})');
    }
  }

  /// Tahmini (Konyakart 2025) ve yolcuların son bildirdiği doluluk.
  String _dolulukYazi(String hat) {
    final simdi = DateTime.now();
    final sv = seviye(hat.split('-').first, gunTipi(simdi), simdi.hour);
    final y = _yolcu[hat.split('-').first];
    return [
      if (sv != null) 'Tahmini: ${sv.ad}',
      if (y != null) 'Yolcular: ${y.ad} (${y.adet} bildirim, ${once(y.son)})',
    ].join(' · ');
  }

  Future<void> _kur() async {
    final hata = await Bekleme.kur(_durak!, _hat!, _yon ?? '', _esik, _tur);
    if (mounted) setState(() => _mesaj = hata);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BeklemeDurum?>(
      valueListenable: Bekleme.durum,
      builder: (context, b, _) => b == null ? _kurulum(context) : _takip(context, b),
    );
  }

  Widget _kurulum(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final renk = Theme.of(context).colorScheme;
    final d = _durak;
    return RefreshIndicator(
      onRefresh: _getir,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Otobüsünü bekle, yaklaşınca haber vereyim.',
            style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Duraktayken telefonu cebine koy; beklediğin otobüs yaklaşınca alarm çalar.'),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.place),
            title: Text(d == null ? 'Durak seç' : d.ad),
            subtitle: Text(d == null ? 'Durak adı veya kodu ile ara' : 'Kod ${d.kod.toUpperCase()}'),
            trailing: const Icon(Icons.search),
            onTap: () async {
              final s = await tumDuraklardanSec(context);
              if (s != null) _durakSecildi(s);
            },
          ),
        ),
        TextButton.icon(
          onPressed: _yakinDurak,
          icon: const Icon(Icons.my_location),
          label: const Text('Bana en yakın durağı seç'),
        ),
        if (_mesaj != null) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_mesaj!)),
        if (d != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Duraktan geçecek otobüsler', style: t.titleMedium)),
            if (_yukleniyor)
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            else
              IconButton(onPressed: _getir, icon: const Icon(Icons.refresh), tooltip: 'Yenile'),
          ]),
          const Text('Beklediğin otobüse dokun.', style: TextStyle(fontSize: 13)),
          for (final g in _liste ?? const <Gelen>[])
            Card(
              color: g.hat == _hat && g.yon == _yon ? renk.primaryContainer : null,
              child: ListTile(
                onTap: () => setState(() { _hat = g.hat; _yon = g.yon; }),
                leading: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFFFC107), borderRadius: BorderRadius.circular(6)),
                  child: Text(g.hat, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.black)),
                ),
                title: Text(g.ad, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([
                  if (g.yon.isNotEmpty) 'Yön: ${g.yon}',
                  _dolulukYazi(g.hat),
                ].where((e) => e.isNotEmpty).join('\n')),
                isThreeLine: true,
                trailing: Text(g.sureYazi, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('Yolcu bildirimleri: son gelenler ve sefer saatleri'),
            subtitle: const Text('Otobüs gelince "Otobüs geldi" de, durağın saatleri oluşsun', style: TextStyle(fontSize: 12)),
            children: [
              DurakBilgisi(
                key: ValueKey(d.kod),
                anahtar: d.kod,
                onerilenHatlar: [for (final g in _liste ?? const <Gelen>[]) g.hat],
              ),
              const SizedBox(height: 8),
            ],
          ),
          const SizedBox(height: 12),
          Text('Kaç dakika kala uyarayım?', style: t.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 2, label: Text('2 dk')),
              ButtonSegment(value: 5, label: Text('5 dk')),
              ButtonSegment(value: 10, label: Text('10 dk')),
            ],
            selected: {_esik},
            onSelectionChanged: (s) => setState(() => _esik = s.first),
          ),
          const SizedBox(height: 8),
          UyariSecici(secili: _tur, degisti: (t) => setState(() => _tur = t)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _hat == null ? null : _kur,
            icon: const Icon(Icons.notifications_active),
            label: Text(_hat == null ? 'Önce otobüsü seç' : '$_hat yaklaşınca haber ver'),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          Veri.plaka == 35
              ? 'Kalan durak sayısı İzmir Büyükşehir Belediyesi açık verisinden (ESHOT) alınır; dakika bundan tahmin edilir.'
              : 'Kalan süreler ATUS\'un "Otobüsüm Nerede?" verisinden alınır (okul projesi denemesi).',
          style: const TextStyle(fontSize: 12),
        ),
      ]),
    );
  }

  Widget _takip(BuildContext context, BeklemeDurum b) {
    final t = Theme.of(context).textTheme;
    final renk = Theme.of(context).colorScheme;
    final saat = b.guncel == null
        ? ''
        : '${b.guncel!.hour.toString().padLeft(2, '0')}:${b.guncel!.minute.toString().padLeft(2, '0')}';
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('${b.hat}${b.yon.isEmpty ? '' : ' · ${b.yon} yönü'}', style: t.titleMedium),
      Text(b.durak.ad, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 24),
      Text(b.caldi ? 'Otobüsün geliyor!' : 'Durağa gelmesine', style: t.titleMedium),
      Text(
        b.dk == null ? '—' : (b.dk == 0 ? 'Durakta' : '${b.dk} dk'),
        style: t.displayLarge?.copyWith(fontWeight: FontWeight.w800, color: b.caldi ? renk.error : null),
      ),
      Text(b.dk == null && b.hata == null ? 'Bu hat şu an listede görünmüyor, takip sürüyor.' : 'Alarm ${b.esikDk} dk kala çalacak'),
      if (saat.isNotEmpty) Text('Son güncelleme $saat · 30 sn\'de bir yenilenir', style: const TextStyle(fontSize: 13)),
      if (b.hata != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(b.hata!, style: TextStyle(color: renk.error))),
      const SizedBox(height: 24),
      ValueListenableBuilder<bool>(
        valueListenable: Alarm.caliyor,
        builder: (_, c, __) => !c
            ? const SizedBox.shrink()
            : FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                    backgroundColor: renk.error,
                    foregroundColor: renk.onError),
                onPressed: Alarm.uyandim,
                icon: const Icon(Icons.alarm_off, size: 32),
                label: const Text('Tamam, alarmı sustur', style: TextStyle(fontSize: 18)),
              ),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: Bekleme.durdur,
        child: const Text('Beklemeyi bitir'),
      ),
      const SizedBox(height: 16),
      const Text('Telefonu kilitleyebilirsin; takip arka planda sürer.', style: TextStyle(fontSize: 13)),
    ]);
  }
}
