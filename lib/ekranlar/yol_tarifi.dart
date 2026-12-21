import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../otobusum.dart';
import '../sehir.dart';
import '../veri.dart';
import '../yol.dart';

const _sari = Color(0xFFFFC107);
const _koyu = Color(0xFF1A1A1A);
const _yesil = Color(0xFF1F9D55);
const _kirmizi = Color(0xFFE4002B);

/// Yol tarifinden "alarm kur" denince Alarm ekranına gönderilen hat ve iniş durağı.
final yolAlarmi = ValueNotifier<(Hat, int)?>(null);

class YolTarifiEkrani extends StatefulWidget {
  final Yer? nereden, nereye;
  const YolTarifiEkrani({super.key, this.nereden, this.nereye});
  @override
  State<YolTarifiEkrani> createState() => _YolTarifiEkraniState();
}

class _YolTarifiEkraniState extends State<YolTarifiEkrani> {
  Yer? _a, _b;
  List<YolSecenegi>? _sonuc;
  List<(Yer, Yer, int)> _gecmis = const [];
  bool _hesapliyor = false;

  @override
  void initState() {
    super.initState();
    _a = widget.nereden;
    _b = widget.nereye;
    _gecmisiYukle();
    if (_a != null && _b != null) WidgetsBinding.instance.addPostFrameCallback((_) => _ara());
  }

  Future<void> _gecmisiYukle() async {
    final g = await RotaGecmisi.oku();
    if (mounted) setState(() => _gecmis = g);
  }

  Future<void> _ara() async {
    final a = _a, b = _b;
    if (a == null || b == null) return;
    setState(() { _hesapliyor = true; _sonuc = null; });
    await Future<void>.delayed(const Duration(milliseconds: 30)); // "hesaplanıyor" görünsün
    final s = YolBulucu.bul(a, b);
    if (!mounted) return;
    setState(() { _sonuc = s; _hesapliyor = false; });
    if (s.isNotEmpty && a.ad != 'Konumum' && b.ad != 'Konumum') {
      await RotaGecmisi.ekle(a, b);
      _gecmisiYukle();
    }
  }

  void _rotaSec(Yer a, Yer b) {
    setState(() { _a = a; _b = b; });
    _ara();
  }

  Future<void> _yerSec(bool nereden) async {
    final y = await showModalBottomSheet<Yer>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _YerSecici(baslik: nereden ? 'Nereden?' : 'Nereye?'),
    );
    if (y == null) return;
    setState(() { if (nereden) { _a = y; } else { _b = y; } });
    _ara();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final veriVar = Sehirler.secili.value.veriVar;
    return Scaffold(
      appBar: AppBar(title: const Text('Yol tarifi')),
      body: !veriVar
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text('${Sehirler.secili.value.ad} için hat ve durak verisi henüz yok. '
                  'Yol tarifi şimdilik Konya ve İzmir\'de çalışıyor.'),
            )
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                  child: Row(children: [
                    Expanded(
                      child: Column(children: [
                        _YerSatiri(simge: Icons.trip_origin, renk: _yesil, etiket: 'Nereden', yer: _a, onTap: () => _yerSec(true)),
                        const Divider(height: 1, indent: 52),
                        _YerSatiri(simge: Icons.place, renk: _kirmizi, etiket: 'Nereye', yer: _b, onTap: () => _yerSec(false)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Yer değiştir',
                      icon: const Icon(Icons.swap_vert),
                      onPressed: () {
                        setState(() { final x = _a; _a = _b; _b = x; });
                        _ara();
                      },
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              if (_hesapliyor)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (_sonuc != null && !_hesapliyor) ..._sonuclar(context),
              if (_sonuc == null && !_hesapliyor) ...[
                if (_gecmis.isNotEmpty) ...[
                  Text('Sık gittiğin rotalar', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final (a, b, n) in _gecmis.take(5))
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: _sari, foregroundColor: _koyu, child: Icon(Icons.history)),
                        title: Text('${a.ad} → ${b.ad}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(n > 1 ? '$n kez aradın' : 'Son aradığın'),
                        trailing: IconButton(
                          tooltip: 'Listeden kaldır',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () async {
                            await RotaGecmisi.sil(a, b);
                            _gecmisiYukle();
                          },
                        ),
                        onTap: () => _rotaSec(a, b),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
                if (populerRotalar().isNotEmpty) ...[
                  Text('Popüler rotalar', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('Öğrencilerin ve yolcuların en çok gidip geldiği yerler', style: t.bodySmall),
                  const SizedBox(height: 8),
                  for (final (a, b) in populerRotalar())
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: _koyu, foregroundColor: _sari, child: Icon(Icons.trending_up)),
                        title: Text('${a.ad} → ${b.ad}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _rotaSec(a, b),
                      ),
                    ),
                ],
              ],
            ]),
    );
  }

  List<Widget> _sonuclar(BuildContext context) {
    final s = _sonuc!;
    if (s.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Bu iki yer arasında aktarmasız ya da tek aktarmalı bir otobüs bulamadım. '
              'Başlangıç ya da varış noktasını en yakın büyük durağa çekip tekrar dene.'),
        ),
        TextButton(onPressed: () => setState(() => _sonuc = null), child: const Text('Popüler rotalara dön')),
      ];
    }
    return [
      Row(children: [
        Expanded(
          child: Text('${s.length} seçenek bulundu',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        TextButton(onPressed: () => setState(() => _sonuc = null), child: const Text('Temizle')),
      ]),
      for (var i = 0; i < s.length; i++) _SecenekKarti(s[i], enIyi: i == 0, nereden: _a!, nereye: _b!),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Süreler durak sayısı ve mesafeden tahmin edilir; trafik ve otobüsü bekleme süresi değişebilir. '
          'Kesin bilgi için Bekle sekmesinden durağa yaklaşan otobüslere bak.',
          style: TextStyle(fontSize: 12),
        ),
      ),
    ];
  }
}

class _YerSatiri extends StatelessWidget {
  final IconData simge;
  final Color renk;
  final String etiket;
  final Yer? yer;
  final VoidCallback onTap;
  const _YerSatiri({required this.simge, required this.renk, required this.etiket, required this.yer, required this.onTap});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(simge, color: renk),
        title: Text(yer?.ad ?? etiket,
            style: TextStyle(
                fontWeight: yer == null ? FontWeight.w400 : FontWeight.w700,
                color: yer == null ? Colors.grey.shade600 : null)),
        subtitle: yer == null ? null : Text(etiket),
        onTap: onTap,
      );
}

/// Bir yol seçeneğinin kartı: adım adım tarif, tahmini süre, yoğunluk, harita ve alarm.
class _SecenekKarti extends StatelessWidget {
  final YolSecenegi s;
  final bool enIyi;
  final Yer nereden, nereye;
  const _SecenekKarti(this.s, {required this.enIyi, required this.nereden, required this.nereye});

  String _dk(double metre) => '${(metre * 1.3 / 75).ceil().clamp(1, 99)} dk';

  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final ilk = s.bacaklar.first, son = s.bacaklar.last;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: enIyi ? const BorderSide(color: _sari, width: 2) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            for (var i = 0; i < s.bacaklar.length; i++) ...[
              if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.chevron_right, size: 18)),
              _HatRozeti(s.bacaklar[i].hat.ana),
            ],
            const SizedBox(width: 8),
            if (enIyi)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: _sari, borderRadius: BorderRadius.circular(6)),
                child: const Text('En hızlı', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            const Spacer(),
            Text('~${s.dakika} dk', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 4),
          Text(
            '${s.aktarmali ? '1 aktarma' : 'Aktarmasız'} · ${s.bacaklar.fold<int>(0, (t, b) => t + b.durakSayisi)} durak · '
            '${mesafeYaz(s.yuruToplam * 1.3)} yürüme',
            style: const TextStyle(fontSize: 12.5),
          ),
          const Divider(height: 18),
          _Adim(Icons.directions_walk, '${ilk.binisDurak.ad} durağına yürü', '${mesafeYaz(s.yuru1 * 1.3)} · ${_dk(s.yuru1)}'),
          for (var i = 0; i < s.bacaklar.length; i++) ...[
            if (i > 0)
              _Adim(Icons.transfer_within_a_station, 'Aktarma: ${s.bacaklar[i].binisDurak.ad} durağına geç',
                  s.aktarmaYuru < 30 ? 'aynı durak' : '${mesafeYaz(s.aktarmaYuru * 1.3)} yürü'),
            _BacakAdimi(s.bacaklar[i], simdi),
          ],
          _Adim(Icons.flag, '${son.inisDurak.ad} durağında in, ${nereye.ad} için yürü',
              '${mesafeYaz(s.yuru2 * 1.3)} · ${_dk(s.yuru2)}'),
          const SizedBox(height: 4),
          Row(children: [
            TextButton.icon(
              onPressed: () => _haritaGoster(context),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Haritada gör'),
            ),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _koyu, foregroundColor: _sari),
              onPressed: () {
                // Aktarmalıda ilk iniş (aktarma durağı) için alarm kurulur
                yolAlarmi.value = (ilk.hat, ilk.inis);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.alarm_add),
              label: Text(s.aktarmali ? 'Aktarmaya alarm' : 'Alarm kur'),
            ),
          ]),
        ]),
      ),
    );
  }

  void _haritaGoster(BuildContext context) {
    final noktalar = <LatLng>[LatLng(nereden.lat, nereden.lng), LatLng(nereye.lat, nereye.lng)];
    final cizgiler = <Polyline>[];
    final yuruyus = <Polyline>[];
    final durakIsaretleri = <Marker>[];
    LatLng p(Durak d) => LatLng(d.lat, d.lng);
    for (final b in s.bacaklar) {
      final l = [for (var i = b.binis; i <= b.inis; i++) p(b.hat.duraklar[i])];
      noktalar.addAll(l);
      cizgiler.add(Polyline(points: l, strokeWidth: 6, color: _koyu.withValues(alpha: 0.8)));
      for (final (d, ad) in [(b.binisDurak, 'Bin: ${b.hat.ana}'), (b.inisDurak, 'İn')]) {
        durakIsaretleri.add(Marker(
          point: p(d),
          width: 120,
          height: 40,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: _sari, borderRadius: BorderRadius.circular(5)),
              child: Text('$ad · ${d.ad}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
            ),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: _koyu, width: 3)),
            ),
          ]),
        ));
      }
    }
    final ilk = s.bacaklar.first, son = s.bacaklar.last;
    yuruyus.add(Polyline(points: [LatLng(nereden.lat, nereden.lng), p(ilk.binisDurak)], strokeWidth: 3, color: Colors.grey));
    yuruyus.add(Polyline(points: [p(son.inisDurak), LatLng(nereye.lat, nereye.lng)], strokeWidth: 3, color: Colors.grey));
    if (s.aktarmali) {
      yuruyus.add(Polyline(points: [p(s.bacaklar[0].inisDurak), p(s.bacaklar[1].binisDurak)], strokeWidth: 3, color: Colors.grey));
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(children: [
              Expanded(
                child: Text('${nereden.ad} → ${nereye.ad}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.titleMedium),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
            ]),
          ),
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(noktalar),
                  padding: const EdgeInsets.all(40),
                  maxZoom: 16.5,
                ),
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.ornek.inecekvar',
                ),
                PolylineLayer(polylines: [...yuruyus, ...cizgiler]),
                MarkerLayer(markers: [
                  ...durakIsaretleri,
                  nereden.ad == 'Konumum'
                      ? Marker(
                          point: LatLng(nereden.lat, nereden.lng),
                          width: BenIsareti.genislik,
                          height: BenIsareti.yukseklik,
                          child: const BenIsareti(),
                        )
                      : Marker(
                          point: LatLng(nereden.lat, nereden.lng),
                          width: 30,
                          height: 30,
                          child: const Icon(Icons.trip_origin, color: _yesil, size: 26),
                        ),
                  Marker(
                    point: LatLng(nereye.lat, nereye.lng),
                    width: 34,
                    height: 34,
                    alignment: Alignment.topCenter,
                    child: const Icon(Icons.place, color: _kirmizi, size: 34),
                  ),
                ]),
                const SimpleAttributionWidget(source: Text('OpenStreetMap katkıcıları')),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _BacakAdimi extends StatelessWidget {
  final Bacak b;
  final DateTime simdi;
  const _BacakAdimi(this.b, this.simdi);
  @override
  Widget build(BuildContext context) {
    final sv = seviye(b.hat.ana, gunTipi(simdi), simdi.hour);
    return _Adim(
      Icons.directions_bus,
      '${b.hat.ana} numaralı otobüse bin (${b.hat.ad})',
      '${b.durakSayisi} durak · ~${b.dakika.round()} dk · ${b.inisDurak.ad} durağında in',
      ek: sv == null
          ? null
          : Text('Bu saatte tahmini yoğunluk: ${sv.ad}',
              style: TextStyle(fontSize: 12, color: sv.renk, fontWeight: FontWeight.w700)),
    );
  }
}

class _Adim extends StatelessWidget {
  final IconData simge;
  final String baslik, alt;
  final Widget? ek;
  const _Adim(this.simge, this.baslik, this.alt, {this.ek});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(simge, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(alt, style: const TextStyle(fontSize: 12.5)),
              if (ek != null) ek!,
            ]),
          ),
        ]),
      );
}

class _HatRozeti extends StatelessWidget {
  final String no;
  const _HatRozeti(this.no);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: _koyu, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.directions_bus, size: 14, color: _sari),
          const SizedBox(width: 3),
          Text(no, style: const TextStyle(color: _sari, fontWeight: FontWeight.w900)),
        ]),
      );
}

/// Nereden/Nereye seçici: konumum, popüler yerler ve tüm duraklar içinde arama.
class _YerSecici extends StatefulWidget {
  final String baslik;
  const _YerSecici({required this.baslik});
  @override
  State<_YerSecici> createState() => _YerSeciciState();
}

class _YerSeciciState extends State<_YerSecici> {
  String _q = '';
  bool _konumAliniyor = false;
  String? _hata;
  late final List<Yer> _duraklar = _durakYerleri();

  /// Aynı adlı ve birbirine yakın (karşılıklı) durakları tek yer olarak toplar.
  static List<Yer> _durakYerleri() {
    final gruplar = <String, List<Durak>>{};
    for (final d in Veri.duraklar.values) {
      final k = '${d.ad}|${(d.lat * 100).round()}|${(d.lng * 100).round()}';
      gruplar.putIfAbsent(k, () => []).add(d);
    }
    final l = [
      for (final g in gruplar.values)
        Yer(g.first.ad, g.map((d) => d.lat).reduce((a, b) => a + b) / g.length,
            g.map((d) => d.lng).reduce((a, b) => a + b) / g.length),
    ]..sort((a, b) => a.ad.compareTo(b.ad));
    return l;
  }

  Future<void> _konumum() async {
    setState(() { _konumAliniyor = true; _hata = null; });
    try {
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
      if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
        setState(() { _konumAliniyor = false; _hata = 'Konum izni verilmedi.'; });
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      if (mounted) Navigator.pop(context, Yer('Konumum', p.latitude, p.longitude));
    } catch (_) {
      if (mounted) setState(() { _konumAliniyor = false; _hata = 'Konum alınamadı. Konum servisinin açık olduğundan emin ol.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = kucuk(_q.trim());
    final populer = populerYerler();
    final aranan = q.isEmpty ? const <Yer>[] : _duraklar.where((y) => kucuk(y.ad).contains(q)).take(60).toList();
    final populerEslesen = q.isEmpty ? populer : populer.where((y) => kucuk(y.ad).contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(children: [
              Expanded(child: Text(widget.baslik, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Durak ya da yer ara: Zafer, Otogar, Kampüs…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: ListView(children: [
              ListTile(
                leading: _konumAliniyor
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.my_location, color: Color(0xFF1E88E5)),
                title: const Text('Konumum', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(_hata ?? 'Şu an bulunduğun yer'),
                onTap: _konumAliniyor ? null : _konumum,
              ),
              if (populerEslesen.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Popüler yerler', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                for (final y in populerEslesen)
                  ListTile(
                    leading: const Icon(Icons.star, color: _sari),
                    title: Text(y.ad),
                    onTap: () => Navigator.pop(context, y),
                  ),
              ],
              if (aranan.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Duraklar', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                for (final y in aranan)
                  ListTile(
                    leading: const Icon(Icons.signpost_outlined),
                    title: Text(y.ad),
                    onTap: () => Navigator.pop(context, y),
                  ),
              ],
              if (q.isNotEmpty && aranan.isEmpty && populerEslesen.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Eşleşen durak yok'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
