import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../hesap.dart';
import '../main.dart' show AnaSayfa;
import '../sehir.dart';
import '../sunucu.dart';
import '../veri.dart';
import 'giris.dart';
import 'secici.dart';

/// Yolcularla birlikte üretilen veri: yolcu durakları, "otobüs geldi", sefer saatleri, kaç dakika kaldı.
/// Resmi verisi olmayan illerde Alarm/Bekle/Harita bunlarla çalışır; Konya ve İzmir'de de "otobüs geldi" kullanılır.

const _sari = Color(0xFFFFC107);
const _koyu = Color(0xFF1A1A1A);
const _mavi = Color(0xFF1E63D6);

/// Bir yolcu durağı için alarm kurulmak istendiğinde Alarm sekmesine gönderilir.
final kitleAlarmi = ValueNotifier<KitleDurak?>(null);

/// İldeki yolcu durakları (harita ve listeler ortak kullanır; 2 dakika önbellek).
class KitleVeri {
  static final duraklar = ValueNotifier<List<KitleDurak>>(const []);
  static DateTime? _son;
  static int _il = 0;

  static Future<List<KitleDurak>> yukle({bool zorla = false}) async {
    final il = Sehirler.secili.value.plaka;
    if (!zorla && il == _il && _son != null && DateTime.now().difference(_son!).inMinutes < 2) return duraklar.value;
    try {
      final l = await Sunucu.kitleDuraklar();
      _il = il;
      _son = DateTime.now();
      duraklar.value = l;
    } catch (_) {}
    return duraklar.value;
  }
}

String dilimSaat(int dilim) =>
    '${(dilim ~/ 6).toString().padLeft(2, '0')}:${(dilim % 6 * 10).toString().padLeft(2, '0')}';

/// Konum izni ve güncel konum (durak eklemek / "geldi" demek için).
Future<Position?> _konum(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      m.showSnackBar(const SnackBar(content: Text('Konum servisi kapalı. Ayarlardan açıp tekrar dene.')));
      return null;
    }
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
      m.showSnackBar(const SnackBar(content: Text('Bunun için konum izni gerekiyor.')));
      return null;
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
    );
  } catch (_) {
    m.showSnackBar(const SnackBar(content: Text('Konum alınamadı. Açık bir yerde tekrar dene.')));
    return null;
  }
}

/// Giriş yapılmamışsa giriş ekranını açar. Giriş yapıldıysa true.
Future<bool> _girisli(BuildContext context) async {
  if (Hesap.girisli) return true;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GirisEkrani()));
  return Hesap.girisli;
}

// ─────────────────────────── "Durak burada" ───────────────────────────

/// Duraktaki yolcu durağı ekler (60 m içinde durak varsa onu onaylar). Eklenen/onaylanan durağı döndürür.
Future<int?> durakBuradaAc(BuildContext context) async {
  if (!await _girisli(context) || !context.mounted) return null;
  final c = TextEditingController();
  final ad = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Durak burada'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          'Şu an bir otobüs durağının yanındaysan adını yaz. 3 farklı yolcu onaylayınca durak herkes için kesinleşir; '
          'durak alarmı ve sefer saatleri bu durak için çalışmaya başlar.',
          style: TextStyle(fontSize: 13.5),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Durağın adı',
            hintText: 'Tabelada ne yazıyor? ör. Hastane Önü',
            border: OutlineInputBorder(),
          ),
        ),
        const Text('Konumun yalnızca durağın yerini belirlemek için kullanılır.', style: TextStyle(fontSize: 12)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Ekle')),
      ],
    ),
  );
  if (ad == null || ad.isEmpty || !context.mounted) return null;
  final m = ScaffoldMessenger.of(context);
  m.showSnackBar(const SnackBar(content: Text('Konumun alınıyor…'), duration: Duration(seconds: 2)));
  final p = await _konum(context);
  if (p == null) return null;
  try {
    final j = await Sunucu.durakOner(ad, p.latitude, p.longitude, p.accuracy);
    final onay = (j['onay'] as num?)?.toInt() ?? 1;
    final adi = j['ad'] as String? ?? ad;
    m.showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(j['mevcutDurak'] == true
          ? 'Burada zaten "$adi" durağı vardı, onayın eklendi ($onay/3). Teşekkürler!'
          : '"$adi" eklendi ($onay/3). İki yolcu daha onaylayınca kesinleşecek.'),
    ));
    await KitleVeri.yukle(zorla: true);
    return (j['id'] as num?)?.toInt();
  } on SunucuHatasi catch (e) {
    m.showSnackBar(SnackBar(content: Text(e.mesaj)));
  }
  return null;
}

// ─────────────────────────── "Otobüs geldi" ───────────────────────────

/// Duraktaki yolcu, gelen otobüsü bildirir. [hatlar]: önerilecek hat numaraları.
Future<bool> otobusGeldiAc(BuildContext context, {required String durak, List<String> hatlar = const []}) async {
  if (!await _girisli(context) || !context.mounted) return false;
  final hat = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Hangi otobüs geldi?', style: Theme.of(ctx).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'Bildirimin bu durağın sefer saatlerini ve "kaç dakikada bir geliyor" bilgisini oluşturur. '
          'Durağın yanında olman gerekir.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in hatlar.take(12))
            ActionChip(
              avatar: const Icon(Icons.directions_bus, size: 18),
              label: Text(h, style: const TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () => Navigator.pop(ctx, h),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: Text(hatlar.isEmpty ? 'Hat numarasını seç' : 'Başka hat'),
            onPressed: () async {
              final h = await hatNoSec(ctx, baslik: 'Hangi otobüs geldi?');
              if (h != null && ctx.mounted) Navigator.pop(ctx, h);
            },
          ),
        ]),
      ]),
    ),
  );
  if (hat == null || !context.mounted) return false;
  final m = ScaffoldMessenger.of(context);
  final p = await _konum(context);
  if (p == null) return false;
  try {
    await Sunucu.geldiBildir(hat, durak, p.latitude, p.longitude, p.accuracy);
    m.showSnackBar(SnackBar(content: Text('$hat numaralı otobüsün geldiğini kaydettik. Teşekkürler! 🚌')));
    return true;
  } on SunucuHatasi catch (e) {
    m.showSnackBar(SnackBar(content: Text(e.mesaj)));
    return false;
  }
}

// ─────────────────────────── Durak bilgisi (her durak için) ───────────────────────────

/// Yaklaşan otobüsler (yolcu durağıysa), son gelişler, genelde geldiği saatler ve "Otobüs geldi" düğmesi.
class DurakBilgisi extends StatefulWidget {
  final String anahtar; // resmi kod ya da 'k' + numara
  final int? kitleId;
  final List<String> onerilenHatlar;
  const DurakBilgisi({super.key, required this.anahtar, this.kitleId, this.onerilenHatlar = const []});
  @override
  State<DurakBilgisi> createState() => _DurakBilgisiState();
}

class _DurakBilgisiState extends State<DurakBilgisi> {
  List<SonGelis>? _son;
  List<SeferDilimi> _sefer = const [];
  List<KitleTahmin> _tahmin = const [];
  List<(String, int)> _hatlar = const [];
  Timer? _zaman;

  @override
  void initState() {
    super.initState();
    _yukle();
    _zaman = Timer.periodic(const Duration(seconds: 30), (_) => _yukle());
  }

  @override
  void dispose() {
    _zaman?.cancel();
    super.dispose();
  }

  Future<void> _yukle() async {
    final gun = gunTipi(DateTime.now());
    final k = widget.kitleId;
    final s = await Future.wait([
      Sunucu.sonGelisler(widget.anahtar).catchError((_) => const <SonGelis>[]),
      Sunucu.seferSaatleri(widget.anahtar, gun).catchError((_) => const <SeferDilimi>[]),
      if (k != null) Sunucu.kitleTahmin(k).catchError((_) => const <KitleTahmin>[]),
      if (k != null) Sunucu.durakHatlari(k).catchError((_) => const <(String, int)>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _son = s[0] as List<SonGelis>;
      _sefer = s[1] as List<SeferDilimi>;
      if (k != null) {
        _tahmin = s[2] as List<KitleTahmin>;
        _hatlar = s[3] as List<(String, int)>;
      }
    });
  }

  List<String> get _oneriler {
    final l = <String>[];
    for (final h in widget.onerilenHatlar) {
      if (!l.contains(h)) l.add(h);
    }
    for (final (h, _) in _hatlar) {
      if (!l.contains(h)) l.add(h);
    }
    for (final g in _son ?? const <SonGelis>[]) {
      if (!l.contains(g.hat)) l.add(g.hat);
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final simdi = DateTime.now();
    final simdiDilim = simdi.hour * 6 + simdi.minute ~/ 10;
    // Hat başına: en az 2 kez görülen 10 dakikalık dilimler = "genelde geldiği saatler"
    final saatler = <String, List<int>>{};
    for (final d in _sefer) {
      if (d.adet >= 2) saatler.putIfAbsent(d.hat, () => []).add(d.dilim);
    }
    final hatSirasi = saatler.keys.toList()..sort((a, b) => saatler[b]!.length.compareTo(saatler[a]!.length));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.kitleId != null) ...[
        Text('Yaklaşan otobüsler', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        if (_tahmin.isEmpty)
          const Text('Şu an bu durağa doğru konum paylaşan otobüs yok.', style: TextStyle(fontSize: 13))
        else
          for (final e in _tahmin)
            Card(
              child: ListTile(
                dense: true,
                leading: _HatRozeti(e.hat),
                title: Text('~${e.dakika} dk', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                subtitle: Text('Konum paylaşan yolcudan · ${e.olcum} geçmiş yolculuğa göre'),
              ),
            ),
        const SizedBox(height: 14),
      ],
      Row(children: [
        Expanded(child: Text('Son gelen otobüsler', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        IconButton(onPressed: _yukle, icon: const Icon(Icons.refresh), tooltip: 'Yenile'),
      ]),
      if (_son == null)
        const LinearProgressIndicator()
      else if (_son!.isEmpty)
        const Text('Son 3 saatte bildirim yok. Otobüs gelince aşağıdaki düğmeye bas!', style: TextStyle(fontSize: 13))
      else
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final g in _son!.take(8))
            Chip(
              avatar: Icon(g.konumdan ? Icons.share_location : Icons.person_pin_circle, size: 18, color: _mavi),
              label: Text('${g.hat} · ${once(g.zaman)}'),
            ),
        ]),
      const SizedBox(height: 14),
      Text('Genelde geldiği saatler (${['hafta içi', 'cumartesi', 'pazar'][gunTipi(simdi)]})',
          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      if (hatSirasi.isEmpty)
        const Text(
          'Henüz yeterli bildirim yok. Yolcular "Otobüs geldi" dedikçe ve konum paylaştıkça bu durağın sefer saatleri burada oluşacak.',
          style: TextStyle(fontSize: 13),
        )
      else
        for (final h in hatSirasi.take(6)) _SeferSatiri(h, saatler[h]!, simdiDilim),
      const SizedBox(height: 14),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: _koyu, foregroundColor: _sari, minimumSize: const Size.fromHeight(52)),
        onPressed: () async {
          if (await otobusGeldiAc(context, durak: widget.anahtar, hatlar: _oneriler)) _yukle();
        },
        icon: const Icon(Icons.directions_bus),
        label: const Text('Otobüs geldi'),
      ),
    ]);
  }
}

class _SeferSatiri extends StatelessWidget {
  final String hat;
  final List<int> dilimler;
  final int simdi;
  const _SeferSatiri(this.hat, this.dilimler, this.simdi);

  @override
  Widget build(BuildContext context) {
    final l = [...dilimler]..sort();
    final sonraki = l.where((d) => d >= simdi).take(4).toList();
    // Ortalama sıklık: art arda gelen dilimler arasındaki fark (aynı saatte birden çok dilim varsa)
    String? siklik;
    if (l.length >= 3) {
      var top = 0, n = 0;
      for (var i = 1; i < l.length; i++) {
        final f = (l[i] - l[i - 1]) * 10;
        if (f <= 90) { top += f; n++; }
      }
      if (n >= 2) siklik = 'yaklaşık ${(top / n).round()} dakikada bir';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _HatRozeti(hat),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                sonraki.isEmpty
                    ? 'Bugün için kalan sefer görünmüyor'
                    : 'Sıradaki: ${sonraki.map(dilimSaat).join(', ')}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (siklik != null) Text(siklik, style: const TextStyle(fontSize: 12.5)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _HatRozeti extends StatelessWidget {
  final String hat;
  const _HatRozeti(this.hat);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: _sari, borderRadius: BorderRadius.circular(6)),
        child: Text(hat, style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.black)),
      );
}

// ─────────────────────────── Yolcu durağı ayrıntısı ───────────────────────────

Future<void> kitleDurakAc(BuildContext context, KitleDurak d) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      maxChildSize: .95,
      builder: (ctx, kaydir) => _KitleDurakSayfasi(d, kaydir),
    ),
  );
}

class _KitleDurakSayfasi extends StatefulWidget {
  final KitleDurak d;
  final ScrollController kaydir;
  const _KitleDurakSayfasi(this.d, this.kaydir);
  @override
  State<_KitleDurakSayfasi> createState() => _KitleDurakSayfasiState();
}

class _KitleDurakSayfasiState extends State<_KitleDurakSayfasi> {
  late int _onay = widget.d.onay;
  bool _bekle = false;

  Future<void> _onayla() async {
    if (!await _girisli(context) || !mounted) return;
    setState(() => _bekle = true);
    final m = ScaffoldMessenger.of(context);
    final p = await _konum(context);
    if (p != null) {
      try {
        final j = await Sunucu.durakOnayla(widget.d.id, p.latitude, p.longitude, p.accuracy);
        setState(() => _onay = (j['onay'] as num?)?.toInt() ?? _onay + 1);
        m.showSnackBar(const SnackBar(content: Text('Onayın eklendi, teşekkürler!')));
        KitleVeri.yukle(zorla: true);
      } on SunucuHatasi catch (e) {
        m.showSnackBar(SnackBar(content: Text(e.mesaj)));
      }
    }
    if (mounted) setState(() => _bekle = false);
  }

  Future<void> _yoneticiSil() async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Durağı kaldır'),
        content: Text('"${widget.d.ad}" herkes için kaldırılacak. Bu işlem kayda geçer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaldır')),
        ],
      ),
    );
    if (evet != true || !mounted) return;
    final m = ScaffoldMessenger.of(context);
    try {
      await Sunucu.yoneticiDurakSil(widget.d.id);
      await KitleVeri.yukle(zorla: true);
      if (mounted) Navigator.pop(context);
      m.showSnackBar(const SnackBar(content: Text('Durak kaldırıldı.')));
    } on SunucuHatasi catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.mesaj)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final kesin = _onay >= 3;
    return ListView(controller: widget.kaydir, padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
      Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(2)),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Icon(kesin ? Icons.signpost : Icons.help_outline, color: kesin ? _koyu : Colors.orange.shade800),
        const SizedBox(width: 8),
        Expanded(child: Text(d.ad, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: 4),
      Text(kesin
          ? 'Yolcu durağı · $_onay yolcu onayladı'
          : 'Onay bekliyor ($_onay/3). Bu durağın yanındaysan ve gerçekten durak varsa onayla.'),
      if (!kesin) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _bekle ? null : _onayla,
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Evet, burada durak var'),
        ),
      ],
      const SizedBox(height: 16),
      DurakBilgisi(anahtar: d.anahtar, kitleId: d.id),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () {
          kitleAlarmi.value = d;
          AnaSayfa.sekme.value = 0;
          Navigator.pop(context);
        },
        icon: const Icon(Icons.alarm_add),
        label: const Text('Bu durakta ineceğim, alarm kur'),
      ),
      if (Sunucu.yonetici.value) ...[
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _yoneticiSil,
          icon: const Icon(Icons.shield, color: Color(0xFFE4002B)),
          label: const Text('Durağı kaldır (yönetici)', style: TextStyle(color: Color(0xFFE4002B))),
        ),
      ],
    ]);
  }
}

// ─────────────────────────── Yolcu durağı seçici ───────────────────────────

/// Yolcu duraklarından seçim (yakından uzağa; konum yoksa ada göre).
Future<KitleDurak?> kitleDurakSec(BuildContext context, {String baslik = 'Durak seç'}) async {
  final l = await KitleVeri.yukle();
  if (!context.mounted) return null;
  Position? p;
  try {
    p = await Geolocator.getLastKnownPosition();
  } catch (_) {}
  if (!context.mounted) return null;
  return showModalBottomSheet<KitleDurak>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _KitleDurakListesi(l, p, baslik),
  );
}

class _KitleDurakListesi extends StatefulWidget {
  final List<KitleDurak> l;
  final Position? p;
  final String baslik;
  const _KitleDurakListesi(this.l, this.p, this.baslik);
  @override
  State<_KitleDurakListesi> createState() => _KitleDurakListesiState();
}

class _KitleDurakListesiState extends State<_KitleDurakListesi> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    double? uzak(KitleDurak d) => p == null ? null : mesafe(p.latitude, p.longitude, d.lat, d.lng);
    final q = kucuk(_q.trim());
    final l = widget.l.where((d) => q.isEmpty || kucuk(d.ad).contains(q)).toList()
      ..sort((a, b) => p == null ? a.ad.compareTo(b.ad) : uzak(a)!.compareTo(uzak(b)!));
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
                hintText: 'Durak adı ara',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: l.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      widget.l.isEmpty
                          ? '${Sehirler.secili.value.ad}\'da henüz yolcu durağı eklenmemiş.\n\n'
                              'Bir durağın yanındayken Harita\'daki "Durak burada" düğmesiyle ilk durağı sen ekle!'
                          : 'Eşleşen durak yok.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: l.length,
                    itemBuilder: (_, i) {
                      final d = l[i];
                      final m = uzak(d);
                      return ListTile(
                        leading: Icon(d.kesin ? Icons.signpost : Icons.help_outline,
                            color: d.kesin ? _koyu : Colors.orange.shade800),
                        title: Text(d.ad),
                        subtitle: Text([
                          if (m != null) mesafeYaz(m),
                          d.kesin ? '${d.onay} onay' : 'onay bekliyor (${d.onay}/3)',
                        ].join(' · ')),
                        onTap: () => Navigator.pop(context, d),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────── Bekle sekmesi (verisi olmayan iller) ───────────────────────────

class KitleBekleEkrani extends StatefulWidget {
  const KitleBekleEkrani({super.key});
  @override
  State<KitleBekleEkrani> createState() => _KitleBekleEkraniState();
}

class _KitleBekleEkraniState extends State<KitleBekleEkrani> {
  Position? _p;
  bool _yukleniyor = true;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    setState(() => _yukleniyor = true);
    await KitleVeri.yukle(zorla: true);
    try {
      _p = await Geolocator.getLastKnownPosition();
      final izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.always || izin == LocationPermission.whileInUse) {
        _p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 10)),
        );
      }
    } catch (_) {}
    if (mounted) setState(() => _yukleniyor = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final il = Sehirler.secili.value.ad;
    return ValueListenableBuilder<List<KitleDurak>>(
      valueListenable: KitleVeri.duraklar,
      builder: (context, hepsi, _) {
        final p = _p;
        final l = [...hepsi];
        if (p != null) {
          l.sort((a, b) =>
              mesafe(p.latitude, p.longitude, a.lat, a.lng).compareTo(mesafe(p.latitude, p.longitude, b.lat, b.lng)));
        }
        return RefreshIndicator(
          onRefresh: _yukle,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text('Otobüs ne zaman gelir?', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              '$il\'da duraklar, sefer saatleri ve "kaç dakika kaldı" bilgisi yolcuların birlikte paylaştığı verilerden oluşuyor. '
              'Ne kadar çok kişi katılırsa o kadar doğru olur.',
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () async {
                final id = await durakBuradaAc(context);
                if (id != null) _yukle();
              },
              icon: const Icon(Icons.add_location_alt),
              label: const Text('Duraktayım: durak burada'),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: Text(p == null ? 'Yolcu durakları' : 'Yakınındaki duraklar', style: t.titleMedium)),
              if (_yukleniyor) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 6),
            if (!_yukleniyor && l.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Henüz yolcu durağı yok. Bir durağın yanındayken yukarıdaki düğmeyle ilk durağı sen ekle; '
                      'Harita\'da da otobüslerin sık durduğu yerler "?" ile gösterilir.'),
                ),
              ),
            for (final d in l.take(30))
              Card(
                child: ListTile(
                  leading: Icon(d.kesin ? Icons.signpost : Icons.help_outline,
                      color: d.kesin ? _koyu : Colors.orange.shade800),
                  title: Text(d.ad, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    if (p != null) mesafeYaz(mesafe(p.latitude, p.longitude, d.lat, d.lng)),
                    d.kesin ? '${d.onay} yolcu onayladı' : 'onay bekliyor (${d.onay}/3)',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => kitleDurakAc(context, d),
                ),
              ),
          ]),
        );
      },
    );
  }
}
