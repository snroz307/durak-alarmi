import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../sehir.dart';
import '../veri.dart';

const _sari = Color(0xFFFFC107);
const _koyu = Color(0xFF1A1A1A);
const _mavi = Color(0xFF1E88E5);

/// Kullanıcının konumu. Önce telefonun bildiği son konum (anında), sonra güncel konum.
/// Konum yalnızca telefonda kullanılır, hiçbir yere gönderilmez.
class _Konum {
  static LatLng? son;

  static Future<void> al(void Function(LatLng) gelince, {bool izinIste = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied && izinIste) izin = await Geolocator.requestPermission();
      if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) return;
      final eski = await Geolocator.getLastKnownPosition();
      if (eski != null) gelince(son = LatLng(eski.latitude, eski.longitude));
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      gelince(son = LatLng(p.latitude, p.longitude));
    } catch (_) {}
  }
}

/// Mavi "buradasın" noktası.
class _BenIsareti extends StatelessWidget {
  const _BenIsareti();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: _mavi,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
        ),
      );
}

class _Nokta extends StatelessWidget {
  final double boyut;
  final Color renk;
  final Color kenar;
  final double kalinlik;
  const _Nokta({this.boyut = 14, this.renk = Colors.white, this.kenar = _koyu, this.kalinlik = 3});
  @override
  Widget build(BuildContext context) => Container(
        width: boyut,
        height: boyut,
        decoration: BoxDecoration(
          color: renk,
          shape: BoxShape.circle,
          border: Border.all(color: kenar, width: kalinlik),
          boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
        ),
      );
}

/// Haritanın sağ altındaki küçük yuvarlak düğme.
class _HaritaDugmesi extends StatelessWidget {
  final IconData simge;
  final String ipucu;
  final VoidCallback onTap;
  const _HaritaDugmesi(this.simge, this.ipucu, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 3,
        child: IconButton(icon: Icon(simge, color: _koyu), tooltip: ipucu, onPressed: onTap),
      );
}

List<LatLng> _noktalar(Hat h) => h.duraklar.map((d) => LatLng(d.lat, d.lng)).toList();

/// Haritayı verilen noktaları (ve varsa kullanıcıyı) gösterecek şekilde yerleştirir.
void _sigdir(MapController c, List<LatLng> pts, {LatLng? ben}) {
  final hepsi = [...pts, if (ben != null) ben];
  if (hepsi.isEmpty) return;
  if (hepsi.length == 1) {
    c.move(hepsi.first, 15);
    return;
  }
  c.fitCamera(CameraFit.bounds(
    bounds: LatLngBounds.fromPoints(hepsi),
    padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
    maxZoom: 16.5,
  ));
}

Widget _ustCubuk(BuildContext context, String baslik) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
      child: Row(children: [
        Expanded(
            child: Text(baslik, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
        IconButton(icon: const Icon(Icons.close), tooltip: 'Kapat', onPressed: () => Navigator.pop(context)),
      ]),
    );

Widget _katmanlar({required List<Widget> ust}) => Stack(children: ust);

// ────────────────────────────────────────────────────────────────────────────
// HAT SEÇİMİ
// ────────────────────────────────────────────────────────────────────────────

/// Haritalı hat seçimi: üstte harita (konumun + yakındaki duraklar), altta aramalı liste.
/// Bir hatta dokununca güzergâhı haritada görünür; "Seç" ile seçilir.
/// Haritada bir durağa dokununca o duraktan geçen hatlar listelenir.
class HatSecPenceresi extends StatefulWidget {
  const HatSecPenceresi({super.key});
  @override
  State<HatSecPenceresi> createState() => _HatSecPenceresiState();
}

class _HatSecPenceresiState extends State<HatSecPenceresi> {
  final _harita = MapController();
  bool _hazir = false;
  String _q = '';
  LatLng? _ben = _Konum.son;
  Hat? _onizleme;
  Durak? _durakFiltresi;
  String? _not; // önizlemede dokunulan durak

  /// Hat id → kullanıcıya en yakın durağı ve uzaklığı.
  Map<String, (Durak, double)> _yakinlik = {};

  @override
  void initState() {
    super.initState();
    if (_ben != null) _yakinlikHesapla();
    _Konum.al((p) {
      if (!mounted) return;
      final ilk = _ben == null;
      setState(() => _ben = p);
      _yakinlikHesapla();
      if (ilk && _hazir && _onizleme == null) _harita.move(p, 15);
    });
  }

  void _yakinlikHesapla() {
    final b = _ben;
    if (b == null) return;
    final m = <String, (Durak, double)>{};
    for (final h in Veri.hatlar) {
      Durak? en;
      var ed = double.infinity;
      for (final d in h.duraklar) {
        final x = mesafe(b.latitude, b.longitude, d.lat, d.lng);
        if (x < ed) {
          ed = x;
          en = d;
        }
      }
      if (en != null) m[h.id] = (en, ed);
    }
    if (mounted) setState(() => _yakinlik = m);
  }

  /// Kullanıcının 700 m çevresindeki duraklar (en yakın 40 tanesi).
  List<Durak> _yakinDuraklar() {
    final b = _ben;
    if (b == null) return const [];
    final l = <(Durak, double)>[];
    for (final d in Veri.duraklar.values) {
      final x = mesafe(b.latitude, b.longitude, d.lat, d.lng);
      if (x <= 700) l.add((d, x));
    }
    l.sort((a, c) => a.$2.compareTo(c.$2));
    return l.take(40).map((e) => e.$1).toList();
  }

  void _onizle(Hat h) {
    setState(() { _onizleme = h; _not = null; });
    if (_hazir) _sigdir(_harita, _noktalar(h), ben: null);
  }

  List<Hat> _liste() {
    Iterable<Hat> l = Veri.hatlar;
    final f = _durakFiltresi;
    if (f != null) l = l.where((h) => h.duraklar.any((d) => d.kod == f.kod));
    if (_q.isNotEmpty) {
      l = l.where((h) =>
          kucuk(h.id).startsWith(_q) || kucuk(h.ad).contains(_q) || h.duraklar.any((d) => kucuk(d.ad).contains(_q)));
    }
    final s = l.toList();
    if (_yakinlik.isNotEmpty) {
      s.sort((a, b) => (_yakinlik[a.id]?.$2 ?? 1e9).compareTo(_yakinlik[b.id]?.$2 ?? 1e9));
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final klavye = MediaQuery.of(context).viewInsets.bottom > 0;
    final yukseklik = MediaQuery.of(context).size.height;
    final il = Sehirler.secili.value;
    final liste = _liste();
    final yakinlar = _yakinDuraklar();
    final on = _onizleme;
    final onNoktalar = on == null ? const <LatLng>[] : _noktalar(on);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: yukseklik * .92,
        child: Column(children: [
          _ustCubuk(context, 'Hat seç'),
          // Harita: klavye açıkken küçülür, liste rahat görünsün
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: klavye ? yukseklik * .16 : yukseklik * .34,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
            child: _katmanlar(ust: [
                    FlutterMap(
                      mapController: _harita,
                      options: MapOptions(
                        initialCenter: _ben ?? LatLng(il.lat, il.lng),
                        initialZoom: _ben != null ? 15 : 12,
                        minZoom: 5,
                        maxZoom: 18,
                        interactionOptions:
                            const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                        onMapReady: () {
                          _hazir = true;
                          if (_onizleme != null) _sigdir(_harita, _noktalar(_onizleme!));
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.ornek.inecekvar',
                        ),
                        if (onNoktalar.length > 1)
                          PolylineLayer(polylines: [
                            Polyline(points: onNoktalar, strokeWidth: 5, color: _koyu.withValues(alpha: 0.75)),
                          ]),
                        MarkerLayer(markers: [
                          // Hat önizlemesi yokken: yakınındaki duraklar (dokun → o duraktan geçen hatlar)
                          if (on == null)
                            for (final d in yakinlar)
                              Marker(
                                point: LatLng(d.lat, d.lng),
                                width: 30,
                                height: 30,
                                child: GestureDetector(
                                  onTap: () => setState(() => _durakFiltresi = d),
                                  child: Center(
                                    child: _Nokta(
                                      boyut: _durakFiltresi?.kod == d.kod ? 20 : 15,
                                      renk: _durakFiltresi?.kod == d.kod ? _sari : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          // Hat önizlemesi: tüm durakları, başı ve sonu belirgin
                          if (on != null)
                            for (var i = 0; i < on.duraklar.length; i++)
                              Marker(
                                point: onNoktalar[i],
                                width: 26,
                                height: 26,
                                child: GestureDetector(
                                  onTap: () => setState(() => _not = '${i + 1}. durak: ${on.duraklar[i].ad}'),
                                  child: Center(
                                    child: (i == 0 || i == on.duraklar.length - 1)
                                        ? const _Nokta(boyut: 18, renk: _sari)
                                        : const _Nokta(boyut: 11, kalinlik: 2.5),
                                  ),
                                ),
                              ),
                          if (_ben != null)
                            Marker(point: _ben!, width: 22, height: 22, child: const _BenIsareti()),
                        ]),
                        const SimpleAttributionWidget(source: Text('OpenStreetMap katkıcıları')),
                      ],
                    ),
                    // Haritanın üstündeki bilgi şeridi
                    Positioned(
                      left: 8,
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black12)],
                        ),
                        child: Text(
                          on != null
                              ? (_not ?? '${on.id} · ${on.duraklar.first.ad} → ${on.duraklar.last.ad}')
                              : _ben == null
                                  ? 'Konumunu açarsan yakınındaki durakları gösteririm.'
                                  : 'Mavi nokta sensin. Bir durağa dokun, oradan geçen hatları göstereyim.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _koyu),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 22,
                      child: Column(children: [
                        if (on != null) ...[
                          _HaritaDugmesi(Icons.close, 'Önizlemeyi kapat', () {
                            setState(() { _onizleme = null; _not = null; });
                            if (_ben != null) _harita.move(_ben!, 15);
                          }),
                          const SizedBox(height: 8),
                        ],
                        _HaritaDugmesi(Icons.my_location, 'Konumuma git', () {
                          if (_ben != null) {
                            _harita.move(_ben!, 16);
                          } else {
                            _Konum.al((p) {
                              if (!mounted) return;
                              setState(() => _ben = p);
                              _yakinlikHesapla();
                              _harita.move(p, 16);
                            });
                          }
                        }),
                      ]),
                    ),
                  ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Hat no, hat adı veya durak: 114, Sille, Konevi…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = kucuk(v.trim())),
            ),
          ),
          if (_durakFiltresi != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  avatar: const Icon(Icons.place, size: 18),
                  label: Text('${_durakFiltresi!.ad} durağından geçenler'),
                  onDeleted: () => setState(() => _durakFiltresi = null),
                ),
              ),
            ),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: Text('Eşleşen hat yok'))
                : ListView.builder(
                    itemCount: liste.length,
                    itemBuilder: (_, i) {
                      final h = liste[i];
                      final y = _yakinlik[h.id];
                      final secili = _onizleme?.id == h.id;
                      final yakin = y != null && y.$2 <= 1000;
                      return ListTile(
                        selected: secili,
                        selectedTileColor: _sari.withValues(alpha: 0.18),
                        leading: CircleAvatar(
                          backgroundColor: yakin ? _sari : const Color(0xFFEEEEEE),
                          foregroundColor: _koyu,
                          child: Text(h.ana, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                        title: Text('${h.id} · ${h.ad}', maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          y == null
                              ? '${h.ozet} · ${h.duraklar.length} durak'
                              : 'Sana en yakın durağı: ${y.$1.ad} · ${mesafeYaz(y.$2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: secili
                            ? FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: _koyu, foregroundColor: _sari),
                                onPressed: () => Navigator.pop(context, h),
                                child: const Text('Seç'),
                              )
                            : const Icon(Icons.map_outlined),
                        // İlk dokunuş haritada gösterir, aynı hatta ikinci dokunuş seçer
                        onTap: () => secili ? Navigator.pop(context, h) : _onizle(h),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// DURAK SEÇİMİ
// ────────────────────────────────────────────────────────────────────────────

/// Haritalı durak seçimi: hattın güzergâhı, durakları ve senin konumun.
/// Haritada bir durağa dokununca altta "Bu durağı seç" kartı çıkar; listeden de seçilebilir.
class DurakSecPenceresi extends StatefulWidget {
  final Hat hat;
  const DurakSecPenceresi(this.hat, {super.key});
  @override
  State<DurakSecPenceresi> createState() => _DurakSecPenceresiState();
}

class _DurakSecPenceresiState extends State<DurakSecPenceresi> {
  final _harita = MapController();
  final _kaydir = ScrollController();
  bool _hazir = false;
  String _q = '';
  LatLng? _ben = _Konum.son;
  int? _isaretli;

  @override
  void initState() {
    super.initState();
    _Konum.al((p) {
      if (mounted) setState(() => _ben = p);
    });
  }

  @override
  void dispose() {
    _kaydir.dispose();
    super.dispose();
  }

  int? _enYakin() {
    final b = _ben;
    if (b == null) return null;
    var bi = -1;
    var bd = double.infinity;
    for (var i = 0; i < widget.hat.duraklar.length; i++) {
      final d = widget.hat.duraklar[i];
      final x = mesafe(b.latitude, b.longitude, d.lat, d.lng);
      if (x < bd) {
        bd = x;
        bi = i;
      }
    }
    return bi < 0 ? null : bi;
  }

  void _isaretle(int i) {
    setState(() => _isaretli = i);
    final d = widget.hat.duraklar[i];
    if (_hazir) _harita.move(LatLng(d.lat, d.lng), max(_harita.camera.zoom, 15.5));
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hat;
    final klavye = MediaQuery.of(context).viewInsets.bottom > 0;
    final yukseklik = MediaQuery.of(context).size.height;
    final noktalar = _noktalar(h);
    final enYakin = _enYakin();
    final sira = List<int>.generate(h.duraklar.length, (i) => i)
        .where((i) => _q.isEmpty || kucuk(h.duraklar[i].etiket).contains(_q))
        .toList();
    final isaretli = _isaretli;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: yukseklik * .92,
        child: Column(children: [
          _ustCubuk(context, 'İneceğin durak · ${h.id}'),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: klavye ? yukseklik * .16 : yukseklik * .38,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
            child: _katmanlar(ust: [
                    FlutterMap(
                      mapController: _harita,
                      options: MapOptions(
                        initialCenter: noktalar.isNotEmpty ? noktalar.first : LatLng(Sehirler.secili.value.lat, Sehirler.secili.value.lng),
                        initialZoom: 13,
                        minZoom: 5,
                        maxZoom: 18,
                        interactionOptions:
                            const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                        onMapReady: () {
                          _hazir = true;
                          _sigdir(_harita, noktalar);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.ornek.inecekvar',
                        ),
                        if (noktalar.length > 1)
                          PolylineLayer(polylines: [
                            Polyline(points: noktalar, strokeWidth: 5, color: _koyu.withValues(alpha: 0.75)),
                          ]),
                        MarkerLayer(markers: [
                          for (var i = 0; i < h.duraklar.length; i++)
                            Marker(
                              point: noktalar[i],
                              width: 30,
                              height: 30,
                              child: GestureDetector(
                                onTap: () => _isaretle(i),
                                child: Center(
                                  child: i == isaretli
                                      ? const _Nokta(boyut: 24, renk: _sari, kalinlik: 4)
                                      : (i == 0 || i == h.duraklar.length - 1)
                                          ? const _Nokta(boyut: 17, renk: _sari)
                                          : const _Nokta(boyut: 13),
                                ),
                              ),
                            ),
                          if (_ben != null)
                            Marker(point: _ben!, width: 22, height: 22, child: const _BenIsareti()),
                        ]),
                        const SimpleAttributionWidget(source: Text('OpenStreetMap katkıcıları')),
                      ],
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Column(children: [
                        _HaritaDugmesi(Icons.my_location, 'Konumuma git', () {
                          if (_ben != null) {
                            _harita.move(_ben!, 16);
                          } else {
                            _Konum.al((p) {
                              if (!mounted) return;
                              setState(() => _ben = p);
                              _harita.move(p, 16);
                            });
                          }
                        }),
                        const SizedBox(height: 8),
                        _HaritaDugmesi(Icons.route, 'Tüm güzergâh', () => _sigdir(_harita, noktalar, ben: _ben)),
                      ]),
                    ),
                    // Haritada seçilen durak kartı
                    if (isaretli != null)
                      Positioned(
                        left: 8,
                        right: 64,
                        bottom: 22,
                        child: Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            child: Row(children: [
                              Expanded(
                                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(h.duraklar[isaretli].ad,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800)),
                                  Text(
                                    '${isaretli + 1}. durak'
                                    '${_ben == null ? '' : ' · sana ${mesafeYaz(mesafe(_ben!.latitude, _ben!.longitude, h.duraklar[isaretli].lat, h.duraklar[isaretli].lng))}'}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ]),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: _koyu, foregroundColor: _sari),
                                onPressed: () => Navigator.pop(context, isaretli),
                                child: const Text('Seç'),
                              ),
                            ]),
                          ),
                        ),
                      ),
                  ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Durak ara: Konevi, Kültürpark…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = kucuk(v.trim())),
            ),
          ),
          Expanded(
            child: sira.isEmpty
                ? const Center(child: Text('Eşleşen durak yok'))
                : ListView.builder(
                    controller: _kaydir,
                    itemCount: sira.length,
                    itemBuilder: (_, j) {
                      final i = sira[j];
                      final d = h.duraklar[i];
                      final uzak = _ben == null ? null : mesafe(_ben!.latitude, _ben!.longitude, d.lat, d.lng);
                      return ListTile(
                        selected: i == isaretli,
                        selectedTileColor: _sari.withValues(alpha: 0.18),
                        leading: CircleAvatar(
                          radius: 15,
                          backgroundColor: i == enYakin ? _mavi : const Color(0xFFEEEEEE),
                          foregroundColor: i == enYakin ? Colors.white : _koyu,
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                        title: Text(d.ad),
                        subtitle: Text(
                          [
                            'kod ${d.kod.toUpperCase()}',
                            if (uzak != null) 'sana ${mesafeYaz(uzak)}',
                            if (i == enYakin) 'sana en yakın durak',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.map_outlined),
                          tooltip: 'Haritada göster',
                          onPressed: () => _isaretle(i),
                        ),
                        onTap: () => Navigator.pop(context, i),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
