import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../alarm.dart';
import '../veri.dart';
import 'secici.dart';
import 'uyari_secici.dart';
import 'yol_tarifi.dart';

class YolculukEkrani extends StatefulWidget {
  const YolculukEkrani({super.key});
  @override
  State<YolculukEkrani> createState() => _YolculukEkraniState();
}

class _YolculukEkraniState extends State<YolculukEkrani> {
  Hat? _hat;
  int? _hedef; // hattın durak listesindeki sıra
  int _once = 1; // 0 = varınca, 1 = 1 durak önce, 2 = 2 durak önce
  String? _mesaj;
  bool _bekle = false;
  UyariTuru _tur = UyariTuru.sesVeTitresim;

  @override
  void initState() {
    super.initState();
    UyariSecici.oku().then((t) { if (mounted) setState(() => _tur = t); });
    yolAlarmi.addListener(_yoldanGeldi);
  }

  @override
  void dispose() {
    yolAlarmi.removeListener(_yoldanGeldi);
    super.dispose();
  }

  /// Yol tarifinde "Alarm kur" denince hat ve iniş durağı buraya doldurulur.
  void _yoldanGeldi() {
    final v = yolAlarmi.value;
    if (v == null || !mounted) return;
    yolAlarmi.value = null;
    setState(() {
      _hat = v.$1;
      _hedef = v.$2;
      _mesaj = 'Yol tarifinden geldi: ${v.$1.ana} numaralı hatta ${v.$1.duraklar[v.$2].ad} durağı seçildi. '
          'Uyarı türünü kontrol edip "Alarmı kur"a bas.';
    });
  }

  /// Alarmın çalacağı mesafe: hedeften [_once] önceki durak ile hedef arası (+60 m pay).
  double _esik() {
    final h = _hat!, e = _hedef!;
    if (_once == 0 || e == 0) return 120;
    final o = h.duraklar[(e - _once).clamp(0, e)], d = h.duraklar[e];
    return (mesafe(o.lat, o.lng, d.lat, d.lng) + 60).clamp(250, 3000).toDouble();
  }

  Future<void> _kur() async {
    setState(() { _bekle = true; _mesaj = null; });
    final hata = await Alarm.kur(_hat!, _hat!.duraklar[_hedef!], _esik(), tur: _tur);
    if (mounted) setState(() { _bekle = false; _mesaj = hata; });
  }

  /// Bulunduğun yere en yakın durağı gösterir (yanlış hatta olup olmadığını kontrol için).
  Future<void> _yakin() async {
    final hata = await Alarm.izinler();
    if (hata != null) { setState(() => _mesaj = hata); return; }
    setState(() => _mesaj = 'Konum alınıyor…');
    final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
    final h = _hat!;
    var bi = 0; var bd = double.infinity;
    for (var i = 0; i < h.duraklar.length; i++) {
      final d = h.duraklar[i];
      final m = mesafe(p.latitude, p.longitude, d.lat, d.lng);
      if (m < bd) { bd = m; bi = i; }
    }
    if (mounted) setState(() => _mesaj = 'Bu hatta sana en yakın durak: ${h.duraklar[bi].ad} (${mesafeYaz(bd)})');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AlarmDurum?>(
      valueListenable: Alarm.durum,
      builder: (context, d, _) => d == null ? _kurulum(context) : _takip(context, d),
    );
  }

  Widget _kurulum(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final h = _hat;
    final simdi = DateTime.now();
    final sv = h == null ? null : seviye(h.ana, gunTipi(simdi), simdi.hour);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('İneceğin durağı seç, uyu.', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text('Durağa yaklaşınca telefon kilitli olsa bile alarm çalar.'),
      const SizedBox(height: 16),
      Card(
        color: const Color(0xFF1A1A1A),
        child: ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFFFC107),
            foregroundColor: Color(0xFF1A1A1A),
            child: Icon(Icons.alt_route),
          ),
          title: const Text('Nereye gidiyorsun?',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          subtitle: const Text('Yol tarifi ve popüler rotalar: hangi otobüse binip nerede ineceğini bul',
              style: TextStyle(color: Colors.white70, fontSize: 12.5)),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFFFFC107)),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const YolTarifiEkrani())),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.directions_bus),
          title: Text(h == null ? 'Hat seç' : '${h.id} · ${h.ad}'),
          subtitle: Text(h == null ? 'Hat no, hat adı veya durak adıyla ara' : h.ozet),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final s = await hatSec(context);
            if (s != null) setState(() { _hat = s; _hedef = null; _mesaj = null; });
          },
        ),
      ),
      if (sv != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('Şu saatte tahmini yoğunluk: ${sv.ad} (ort. ${sv.binis} biniş/saat)',
              style: TextStyle(color: sv.renk, fontWeight: FontWeight.w700)),
        ),
      Card(
        child: ListTile(
          enabled: h != null,
          leading: const Icon(Icons.place),
          title: Text(_hedef == null ? 'İneceğim durak' : h!.duraklar[_hedef!].ad),
          subtitle: Text(_hedef == null ? 'Durak adıyla ara' : '${_hedef! + 1}. durak · kod ${h!.duraklar[_hedef!].kod.toUpperCase()}'),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final i = await durakSec(context, h!);
            if (i != null) setState(() => _hedef = i);
          },
        ),
      ),
      const SizedBox(height: 16),
      Text('Ne zaman uyarılayım?', style: t.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 1, label: Text('1 durak önce')),
          ButtonSegment(value: 2, label: Text('2 durak önce')),
          ButtonSegment(value: 0, label: Text('Varınca')),
        ],
        selected: {_once},
        onSelectionChanged: (s) => setState(() => _once = s.first),
      ),
      if (h != null && _hedef != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Alarm, durağa yaklaşık ${mesafeYaz(_esik())} kala çalacak.'),
        ),
      const SizedBox(height: 16),
      UyariSecici(secili: _tur, degisti: (t) => setState(() => _tur = t)),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: h == null || _hedef == null || _bekle ? null : _kur,
        icon: const Icon(Icons.alarm_on),
        label: Text(_bekle ? 'Hazırlanıyor…' : 'Alarmı kur'),
      ),
      if (h != null)
        TextButton.icon(onPressed: _yakin, icon: const Icon(Icons.my_location), label: const Text('Bu hatta bana en yakın durak hangisi?')),
      if (_mesaj != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_mesaj!)),
      const SizedBox(height: 16),
      const Text(
        'İpucu: Uygulamayı son uygulamalar ekranından kaydırıp kapatma. '
        'Bildirim çubuğundaki "Durak alarmı açık" bildirimi takibin sürdüğünü gösterir.',
        style: TextStyle(fontSize: 13),
      ),
    ]);
  }

  Widget _takip(BuildContext context, AlarmDurum d) {
    final t = Theme.of(context).textTheme;
    final renk = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Hat ${d.hat.id} · ${d.hat.ad}', style: t.titleMedium),
      const SizedBox(height: 4),
      Text(d.hedef.ad, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 24),
      Text(d.caldi ? 'Durağın geliyor!' : 'Durağa kuş uçuşu', style: t.titleMedium),
      Text(d.kalan == null ? 'Konum bekleniyor…' : mesafeYaz(d.kalan!),
          style: t.displayLarge?.copyWith(fontWeight: FontWeight.w800, color: d.caldi ? renk.error : null)),
      const SizedBox(height: 8),
      Text('Alarm ${mesafeYaz(d.esik)} kala çalacak'
          '${d.dogruluk == null ? '' : ' · GPS doğruluğu ±${d.dogruluk!.round()} m'}'),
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
                label: const Text('Uyandım, alarmı sustur', style: TextStyle(fontSize: 18)),
              ),
      ),
      Text('Uyarı: ${d.tur.ad}', style: const TextStyle(fontSize: 13)),
      const SizedBox(height: 12),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () => Alarm.durdur(),
        child: const Text('Yolculuğu bitir'),
      ),
      const SizedBox(height: 20),
      const Text('Telefonu kilitleyebilirsin. Takip arka planda devam eder.', style: TextStyle(fontSize: 13)),
    ]);
  }
}
