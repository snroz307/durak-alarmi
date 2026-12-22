import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../hesap.dart';
import '../izmir.dart';
import '../otobusum.dart';
import '../paylasim.dart';
import '../sehir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'giris.dart';
import 'kitle.dart';
import 'kvkk.dart';
import 'otobusum_ekrani.dart';
import 'secici.dart';

const _sari = Color(0xFFFFC107);
const _koyu = Color(0xFF1A1A1A);

/// Canlı harita: yolcuların paylaştığı otobüsler, senin konumun ve (Konya'da) seçilen hattın durakları.
class HaritaEkrani extends StatefulWidget {
  const HaritaEkrani({super.key});
  @override
  State<HaritaEkrani> createState() => _HaritaEkraniState();
}

class _HaritaEkraniState extends State<HaritaEkrani> {
  final _harita = MapController();
  List<CanliOtobus> _otobusler = [];
  List<(double, double, String)> _resmi = []; // İzmir: ESHOT'un resmi canlı konumları
  LatLng? _ben;
  Hat? _hat; // Konya'da güzergâhı gösterilecek hat
  String? _filtre; // yalnızca bu hat numarası
  Timer? _zamanlayici;
  String? _hata;
  int _il = Sehirler.secili.value.plaka;
  double _zoom = 12;
  LatLngBounds? _gorunen;
  // Verisi olmayan iller: yolcularla birlikte öğrenilen duraklar, durma yerleri ve güzergâh
  List<(double, double, int)> _durmalar = [];
  List<(int, int, int)> _guzergah = [];
  String? _guzergahHat;
  DateTime? _kitleSon;

  @override
  void initState() {
    super.initState();
    Sehirler.secili.addListener(_ilDegisti);
    Hesap.durum.addListener(_yenile);
    Paylasim.bitisNedeni.addListener(_bitisGoster);
    KitleVeri.duraklar.addListener(_kitleDegisti);
    _yenile();
    _konumumuAl(tasi: false);
    _zamanlayici = Timer.periodic(const Duration(seconds: 10), (_) => _yenile());
  }

  @override
  void dispose() {
    Sehirler.secili.removeListener(_ilDegisti);
    Hesap.durum.removeListener(_yenile);
    Paylasim.bitisNedeni.removeListener(_bitisGoster);
    KitleVeri.duraklar.removeListener(_kitleDegisti);
    _zamanlayici?.cancel();
    super.dispose();
  }

  void _ilDegisti() {
    final s = Sehirler.secili.value;
    if (s.plaka == _il) return;
    _il = s.plaka;
    setState(() { _hat = null; _filtre = null; _otobusler = []; _durmalar = []; _guzergah = []; _guzergahHat = null; });
    _kitleSon = null;
    _harita.move(LatLng(s.lat, s.lng), 12);
    _yenile();
  }

  void _kitleDegisti() {
    if (mounted) setState(() {});
  }

  /// Verisi olmayan illerde: yolcu durakları ve durma yerleri (dakikada bir), seçili hattın güzergâhı.
  Future<void> _kitleYenile() async {
    if (Sehirler.secili.value.veriVar) return;
    final simdi = DateTime.now();
    if (_kitleSon == null || simdi.difference(_kitleSon!).inSeconds >= 60) {
      _kitleSon = simdi;
      await KitleVeri.yukle(zorla: true);
      final d = await Sunucu.durmaOnerileri().catchError((_) => const <(double, double, int)>[]);
      if (mounted) setState(() => _durmalar = d);
    }
    if (_filtre != _guzergahHat) {
      final h = _filtre;
      _guzergahHat = h;
      final g = h == null ? const <(int, int, int)>[] : await Sunucu.guzergah(h).catchError((_) => const <(int, int, int)>[]);
      if (mounted && _guzergahHat == h) setState(() => _guzergah = g);
    }
  }

  void _bitisGoster() {
    final n = Paylasim.bitisNedeni.value;
    if (n != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n)));
  }

  Future<void> _yenile() async {
    _kitleYenile();
    // İzmir'de hat seçiliyse belediyenin resmi canlı konumları (giriş gerekmez)
    if (Sehirler.secili.value.plaka == 35 && _filtre != null) {
      try {
        final r = await Izmir.hatKonumlari(_filtre!);
        if (mounted) setState(() => _resmi = r);
      } catch (_) {}
    } else if (_resmi.isNotEmpty && mounted) {
      setState(() => _resmi = []);
    }
    if (!Hesap.girisli) {
      if (mounted) setState(() => _otobusler = []);
      return;
    }
    try {
      final l = await Sunucu.canliListe();
      if (mounted) setState(() { _otobusler = l; _hata = null; });
    } catch (_) {
      if (mounted) setState(() => _hata = 'Canlı konumlar alınamadı.');
    }
  }

  Future<void> _konumumuAl({bool tasi = true}) async {
    try {
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        if (!tasi) return;
        izin = await Geolocator.requestPermission();
      }
      if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) return;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      if (!mounted) return;
      setState(() => _ben = LatLng(p.latitude, p.longitude));
      if (tasi) _harita.move(_ben!, 15);
    } catch (_) {}
  }

  /// Haritada gösterilecek duraklar: seçili hattın hepsi; yoksa (Konya'da) yakınlaşınca ekrandakiler.
  List<Durak> _durakIsaretleri() {
    if (_hat != null) return _hat!.duraklar;
    final b = _gorunen;
    if (!Sehirler.secili.value.veriVar || b == null || _zoom < 14.5) return const [];
    final l = <Durak>[];
    for (final d in Veri.duraklar.values) {
      if (b.contains(LatLng(d.lat, d.lng))) {
        l.add(d);
        if (l.length >= 400) break;
      }
    }
    return l;
  }

  void _durakAyrinti(Durak d) {
    final hatlar = durakHatlari()[d.kod] ?? const <String>[];
    final anaHatlar = hatlar.map((h) => h.split('-').first).toSet();
    final yaklasan = _otobusler.where((o) => anaHatlar.contains(o.hat)).toList();
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.signpost, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Text(d.ad, style: Theme.of(ctx).textTheme.titleLarge)),
          ]),
          Text('Durak kodu ${d.kod.toUpperCase()}', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 14),
          Text(hatlar.isEmpty ? 'Bu duraktan geçen hat bilgisi yok.' : 'Buradan geçen hatlar',
              style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final h in hatlar)
              ActionChip(
                label: Text(h, style: const TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () {
                  Navigator.pop(ctx);
                  final hat = Veri.hatlar.where((x) => x.id == h).firstOrNull;
                  if (hat == null) return;
                  setState(() { _hat = hat; _filtre = hat.ana; });
                  _hattaOdaklan(hat);
                  _yenile();
                },
              ),
          ]),
          if (yaklasan.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Yolcuların paylaştığı otobüsler', style: Theme.of(ctx).textTheme.titleMedium),
            for (final o in yaklasan)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _HatRozeti(o.hat),
                title: Text('Durağa ${mesafeYaz(mesafe(d.lat, d.lng, o.lat, o.lng))} uzakta'),
                subtitle: Text('Güncelleme: ${once(o.zaman)}'),
              ),
          ],
          const SizedBox(height: 8),
          const Text('Bir hatta dokunursan güzergâhı ve bütün durakları haritada görünür.', style: TextStyle(fontSize: 12)),
          const Divider(height: 28),
          DurakBilgisi(anahtar: d.kod, onerilenHatlar: anaHatlar.toList()),
        ]),
      ),
    );
  }

  void _durmaBilgi(int adet) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Burada durak olabilir'),
        content: Text(
          'Konum paylaşan otobüsler burada $adet farklı yolculukta durdu; ama henüz kimse durak eklemedi. '
          'Trafik ışığı da olabilir. Bu noktadaysan ve gerçekten bir durak varsa "Durak burada" ile ekle.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              durakBuradaAc(context);
            },
            child: const Text('Durak burada'),
          ),
        ],
      ),
    );
  }

  void _hattaOdaklan(Hat h) {
    if (h.duraklar.isEmpty) return;
    _harita.fitCamera(CameraFit.coordinates(
      coordinates: h.duraklar.map((d) => LatLng(d.lat, d.lng)).toList(),
      padding: const EdgeInsets.fromLTRB(40, 120, 40, 160),
    ));
  }

  Future<void> _durakAra() async {
    final d = await tumDuraklardanSec(context);
    if (d == null || !mounted) return;
    setState(() { _hat = null; _filtre = null; });
    _harita.move(LatLng(d.lat, d.lng), 17);
    _durakAyrinti(d);
  }

  /// Otobüsün sana kaç dakikada gelebileceğine dair kaba tahmin:
  /// kuş uçuşu mesafe × 1,3 (yol kıvrımları) ÷ hız (paylaşılan hız ya da ortalama 18 km/sa).
  String _tahmin(CanliOtobus o) {
    final ben = _ben;
    if (ben == null) return 'Konumunu açarsan sana uzaklığını gösteririm.';
    final m = mesafe(ben.latitude, ben.longitude, o.lat, o.lng);
    final v = (o.hiz != null && o.hiz! > 3) ? o.hiz! : 5.0;
    final dk = (m * 1.3 / v / 60).round();
    return 'Sana ${mesafeYaz(m)} uzakta · yaklaşık ${dk < 1 ? 1 : dk} dk (tahmin)';
  }

  void _otobusAyrinti(CanliOtobus o) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _HatRozeti(o.hat, buyuk: true),
            const SizedBox(width: 12),
            Expanded(child: Text('Yolcu paylaşımı', style: Theme.of(ctx).textTheme.titleLarge)),
          ]),
          const SizedBox(height: 12),
          Text(_tahmin(o), style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('Son güncelleme: ${once(o.zaman)}'
              '${o.hiz != null ? ' · hız ${(o.hiz! * 3.6).round()} km/sa' : ''}'),
          const SizedBox(height: 10),
          const Text(
            'Bu konum otobüsteki bir yolcunun telefonundan geliyor; kim olduğu gösterilmez. '
            'Tahmin kuş uçuşu mesafeye göre hesaplanır, trafik ve duraklar hesaba katılmaz.',
            style: TextStyle(fontSize: 12),
          ),
        ]),
      ),
    );
  }

  Future<void> _paylasimBaslat() async {
    if (!await girisGerekli(context)) return;
    if (!mounted) return;
    final p = await KonumRizasi.sor(context);
    if (!p || !mounted) return;
    final hat = await hatNoSec(context, baslik: 'Hangi otobüstesin?');
    if (hat == null || !mounted) return;
    final hata = await Paylasim.baslat(hat);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(hata ?? 'Teşekkürler! $hat otobüsünün yeri yolculara gösteriliyor.'),
    ));
    _yenile();
  }

  @override
  Widget build(BuildContext context) {
    final s = Sehirler.secili.value;
    final gorunen = _otobusler.where((o) => _filtre == null || o.hat == _filtre).toList();
    final hatNoktalari = _hat?.duraklar.map((d) => LatLng(d.lat, d.lng)).toList() ?? const <LatLng>[];
    return Stack(children: [
      FlutterMap(
        mapController: _harita,
        options: MapOptions(
          initialCenter: LatLng(s.lat, s.lng),
          initialZoom: 12,
          minZoom: 5,
          maxZoom: 18,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          onPositionChanged: (kamera, _) {
            final z = kamera.zoom, b = kamera.visibleBounds;
            if ((z - _zoom).abs() > 0.05 || _gorunen == null || b.center.latitude != _gorunen!.center.latitude) {
              // Harita kendi çizimi sırasında da haber verebilir; güncellemeyi çizimden sonraya bırak
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() { _zoom = z; _gorunen = b; });
              });
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.ornek.inecekvar',
          ),
          if (hatNoktalari.length > 1)
            PolylineLayer(polylines: [Polyline(points: hatNoktalari, strokeWidth: 5, color: _koyu.withValues(alpha: 0.7))]),
          // Yolculardan öğrenilen güzergâh (verisi olmayan illerde, hat seçilince)
          if (!s.veriVar && _filtre != null && _guzergah.isNotEmpty)
            CircleLayer(circles: [
              for (final (hx, hy, adet) in _guzergah)
                CircleMarker(
                  point: LatLng((hx + 0.5) / 1000, (hy + 0.5) / 1000),
                  radius: 48,
                  useRadiusInMeter: true,
                  color: _koyu.withValues(alpha: (0.18 + adet * 0.04).clamp(0.18, 0.55).toDouble()),
                ),
            ]),
          if (!s.veriVar)
            MarkerLayer(markers: [
              if (_zoom >= 14)
                for (final (la, lo, adet) in _durmalar)
                  if (_gorunen == null || _gorunen!.contains(LatLng(la, lo)))
                  Marker(
                    point: LatLng(la, lo),
                    width: 26,
                    height: 26,
                    child: GestureDetector(onTap: () => _durmaBilgi(adet), child: const _DurmaIsareti()),
                  ),
              if (_zoom >= 12.5)
                for (final d in KitleVeri.duraklar.value)
                  if (_gorunen == null || _gorunen!.contains(LatLng(d.lat, d.lng)))
                  Marker(
                    point: LatLng(d.lat, d.lng),
                    width: 160,
                    height: 20,
                    child: GestureDetector(
                      onTap: () => kitleDurakAc(context, d),
                      child: _KitleDurakIsareti(d, etiket: _zoom >= 15.5),
                    ),
                  ),
            ]),
          MarkerLayer(markers: [
            for (final d in _durakIsaretleri())
              Marker(
                point: LatLng(d.lat, d.lng),
                width: 160,
                height: 18,
                child: GestureDetector(
                  onTap: () => _durakAyrinti(d),
                  child: _DurakIsareti(d.ad, etiket: _zoom >= 16.3 || (_hat != null && _zoom >= 14.5)),
                ),
              ),
            if (_ben != null)
              Marker(
                point: _ben!,
                width: BenIsareti.genislik,
                height: BenIsareti.yukseklik,
                child: BenIsareti(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OtobusumEkrani())),
                ),
              ),
            for (final r in _resmi)
              Marker(
                point: LatLng(r.$1, r.$2),
                width: 56,
                height: 40,
                child: GestureDetector(
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('${_filtre ?? ''} · ESHOT canlı konum'
                        '${r.$3.isEmpty ? '' : ' · ${r.$3} yönü'}'
                        '${_ben == null ? '' : ' · sana ${mesafeYaz(mesafe(_ben!.latitude, _ben!.longitude, r.$1, r.$2))}'}'),
                  )),
                  child: _OtobusIsareti(_filtre ?? '', resmi: true),
                ),
              ),
            for (final o in gorunen)
              Marker(
                point: LatLng(o.lat, o.lng),
                width: 56,
                height: 40,
                child: GestureDetector(onTap: () => _otobusAyrinti(o), child: _OtobusIsareti(o.hat)),
              ),
          ]),
          RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap katkıcıları')]),
        ],
      ),
      // Üst bilgi kartı
      Positioned(
        left: 12,
        right: 12,
        top: 12,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(children: [
              const Icon(Icons.directions_bus_filled),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.veriVar && _hat == null && _zoom < 14.5
                      ? 'Durakları görmek için yakınlaştır'
                      : !Hesap.girisli
                      ? 'Canlı otobüsleri görmek için giriş yap'
                      : _resmi.isNotEmpty
                      ? '$_filtre: ${_resmi.length} otobüs (ESHOT canlı)'
                          '${gorunen.isEmpty ? '' : ' + ${gorunen.length} yolcu paylaşımı'}'
                      : _hata ??
                          (gorunen.isEmpty
                              ? 'Şu an ${_filtre ?? s.ad} için paylaşım yok'
                              : '${gorunen.length} otobüs yolcular tarafından paylaşılıyor'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (s.veriVar)
                IconButton(tooltip: 'Durak ara', onPressed: _durakAra, icon: const Icon(Icons.search)),
              if (!Hesap.girisli)
                TextButton(onPressed: () => girisGerekli(context), child: const Text('Giriş'))
              else
                TextButton.icon(
                  onPressed: () async {
                    if (s.veriVar) {
                      final h = await hatSec(context);
                      setState(() { _hat = h; _filtre = h?.ana; });
                      if (h != null) _hattaOdaklan(h);
                      _yenile();
                    } else {
                      final h = await hatNoSec(context, baslik: 'Hangi hattı görmek istiyorsun?');
                      setState(() => _filtre = h);
                    }
                  },
                  icon: const Icon(Icons.filter_list, size: 18),
                  label: Text(_filtre ?? 'Hat'),
                ),
              if (_filtre != null)
                IconButton(
                  onPressed: () => setState(() { _filtre = null; _hat = null; }),
                  icon: const Icon(Icons.close, size: 18),
                ),
            ]),
          ),
        ),
      ),
      if (!s.veriVar)
        Positioned(
          right: 12,
          bottom: 150,
          child: FloatingActionButton.extended(
            heroTag: 'durak_burada',
            backgroundColor: _koyu,
            foregroundColor: _sari,
            onPressed: () async {
              await durakBuradaAc(context);
              _kitleSon = null;
              _kitleYenile();
            },
            icon: const Icon(Icons.add_location_alt),
            label: const Text('Durak burada'),
          ),
        ),
      // Konumum düğmesi
      Positioned(
        right: 12,
        bottom: 96,
        child: FloatingActionButton.small(
          heroTag: 'konumum',
          backgroundColor: Colors.white,
          foregroundColor: _koyu,
          onPressed: () => _konumumuAl(),
          child: const Icon(Icons.my_location),
        ),
      ),
      // Paylaşım düğmesi / durumu
      Positioned(
        left: 12,
        right: 12,
        bottom: 16,
        child: ValueListenableBuilder<PaylasimDurum?>(
          valueListenable: Paylasim.durum,
          builder: (context, d, _) => d == null
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                  onPressed: _paylasimBaslat,
                  icon: const Icon(Icons.share_location),
                  label: const Text('Otobüsteyim, yolculara yardım et'),
                )
              : Card(
                  color: _sari,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    child: Row(children: [
                      const Icon(Icons.share_location, color: _koyu),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d.hat} için konumun paylaşılıyor',
                              style: const TextStyle(color: _koyu, fontWeight: FontWeight.w800)),
                          Text(d.uyari ?? '${once(d.basladi)} başladı · kimliğin gösterilmiyor',
                              style: const TextStyle(color: _koyu, fontSize: 12)),
                        ]),
                      ),
                      FilledButton(
                        onPressed: () => Paylasim.durdur(neden: 'Paylaşım durduruldu. Teşekkürler!'),
                        child: const Text('Durdur'),
                      ),
                    ]),
                  ),
                ),
        ),
      ),
    ]);
  }
}

/// Yolcu durağı işareti: kesinleşmiş (3+ onay) koyu, onay bekleyen turuncu.
class _KitleDurakIsareti extends StatelessWidget {
  final KitleDurak d;
  final bool etiket;
  const _KitleDurakIsareti(this.d, {required this.etiket});
  @override
  Widget build(BuildContext context) {
    final renk = d.kesin ? _koyu : const Color(0xFFE67E00);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: d.kesin ? Colors.white : const Color(0xFFFFE0B2),
          shape: BoxShape.circle,
          border: Border.all(color: renk, width: 3),
        ),
      ),
      if (etiket) ...[
        const SizedBox(width: 3),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(4)),
            child: Text(d.kesin ? d.ad : '${d.ad} (${d.onay}/3)',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: renk)),
          ),
        ),
      ],
    ]);
  }
}

/// Otobüslerin sık durduğu ama durak eklenmemiş yer.
class _DurmaIsareti extends StatelessWidget {
  const _DurmaIsareti();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: const Color(0xCCFFB74D),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Center(child: Text('?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white))),
        ),
      );
}

/// Konum paylaşımı için ayrı açık rıza (bir kez sorulur, telefonda saklanır).
class KonumRizasi {
  static bool _verildi = false;

  static Future<bool> sor(BuildContext context) async {
    if (_verildi) return true;
    final evet = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konum paylaşımı'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              '• Otobüsün yeri diğer yolculara gösterilir, kim olduğun gösterilmez.\n'
              '• Konumun yaklaşık 11 metreye yuvarlanır; canlı konum 5 dakika içinde silinir.\n'
              '• Paylaşım bitince yolculuğun, ilk ve son 300 metresi atılarak anonim olarak hattın güzergâhına, '
              'sefer saatlerine ve "kaç dakika kaldı" tahminine eklenir; kimliğinle ilişkilendirilmez.\n'
              '• Paylaşım en fazla 90 dakika sürer, otobüsten inince kendiliğinden durur.\n'
              '• İstediğin an "Durdur"a basabilirsin.',
              style: TextStyle(height: 1.5),
            ),
            const SizedBox(height: 10),
            const Text(konumRizaMetni, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            TextButton(onPressed: () => kvkkAc(ctx), child: const Text('Aydınlatma Metni')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Onaylıyorum')),
        ],
      ),
    );
    _verildi = evet ?? false;
    return _verildi;
  }
}

class _OtobusIsareti extends StatelessWidget {
  final String hat;
  final bool resmi; // belediyenin canlı verisi (mavi çerçeve) / yolcu paylaşımı (sarı çerçeve)
  const _OtobusIsareti(this.hat, {this.resmi = false});
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: _koyu,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: resmi ? const Color(0xFF42A5F5) : _sari, width: 2),
            boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.directions_bus_filled, size: 14, color: _sari),
            const SizedBox(width: 3),
            Flexible(
              child: Text(hat,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ]),
        ),
      );
}

class _HatRozeti extends StatelessWidget {
  final String hat;
  final bool buyuk;
  const _HatRozeti(this.hat, {this.buyuk = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: buyuk ? 10 : 7, vertical: buyuk ? 5 : 2),
        decoration: BoxDecoration(color: _sari, borderRadius: BorderRadius.circular(8)),
        child: Text(hat,
            style: TextStyle(fontWeight: FontWeight.w900, color: _koyu, fontSize: buyuk ? 20 : 13)),
      );
}

class _DurakIsareti extends StatelessWidget {
  final String ad;
  final bool etiket;
  const _DurakIsareti(this.ad, {required this.etiket});
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: _koyu, width: 3.5),
            boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
          ),
        ),
        if (etiket)
          Positioned(
            top: 19,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(5)),
                child: Text(ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _koyu)),
              ),
            ),
          ),
      ]);
}
