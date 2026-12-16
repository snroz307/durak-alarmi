import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'veri.dart';

/// Bir il: plaka kodu, adı ve il merkezinin yaklaşık konumu.
class Sehir {
  final int plaka;
  final String ad;
  final double lat;
  final double lng;
  const Sehir(this.plaka, this.ad, this.lat, this.lng);

  /// Sunucuda il bu kodla tutulur: '06', '42'…
  String get kod => plaka.toString().padLeft(2, '0');

  /// Resmi durak/hat verisi uygulamada olan iller.
  bool get veriVar => plaka == 42 || plaka == 35;

  /// Geçmiş biniş verisinden yoğunluk tahmini olan iller.
  bool get yogunlukVar => plaka == 42;
}

const iller = <Sehir>[
  Sehir(1, 'Adana', 37.00, 35.32), Sehir(2, 'Adıyaman', 37.76, 38.28), Sehir(3, 'Afyonkarahisar', 38.76, 30.54),
  Sehir(4, 'Ağrı', 39.72, 43.05), Sehir(5, 'Amasya', 40.65, 35.83), Sehir(6, 'Ankara', 39.93, 32.86),
  Sehir(7, 'Antalya', 36.89, 30.71), Sehir(8, 'Artvin', 41.18, 41.82), Sehir(9, 'Aydın', 37.85, 27.85),
  Sehir(10, 'Balıkesir', 39.65, 27.89), Sehir(11, 'Bilecik', 40.14, 29.98), Sehir(12, 'Bingöl', 38.88, 40.50),
  Sehir(13, 'Bitlis', 38.40, 42.11), Sehir(14, 'Bolu', 40.74, 31.61), Sehir(15, 'Burdur', 37.72, 30.29),
  Sehir(16, 'Bursa', 40.19, 29.06), Sehir(17, 'Çanakkale', 40.15, 26.41), Sehir(18, 'Çankırı', 40.60, 33.62),
  Sehir(19, 'Çorum', 40.55, 34.95), Sehir(20, 'Denizli', 37.78, 29.09), Sehir(21, 'Diyarbakır', 37.91, 40.24),
  Sehir(22, 'Edirne', 41.68, 26.56), Sehir(23, 'Elazığ', 38.67, 39.22), Sehir(24, 'Erzincan', 39.75, 39.49),
  Sehir(25, 'Erzurum', 39.90, 41.27), Sehir(26, 'Eskişehir', 39.78, 30.52), Sehir(27, 'Gaziantep', 37.07, 37.38),
  Sehir(28, 'Giresun', 40.91, 38.39), Sehir(29, 'Gümüşhane', 40.46, 39.48), Sehir(30, 'Hakkari', 37.58, 43.74),
  Sehir(31, 'Hatay', 36.20, 36.16), Sehir(32, 'Isparta', 37.76, 30.55), Sehir(33, 'Mersin', 36.81, 34.64),
  Sehir(34, 'İstanbul', 41.01, 28.98), Sehir(35, 'İzmir', 38.42, 27.14), Sehir(36, 'Kars', 40.60, 43.10),
  Sehir(37, 'Kastamonu', 41.38, 33.78), Sehir(38, 'Kayseri', 38.72, 35.49), Sehir(39, 'Kırklareli', 41.73, 27.22),
  Sehir(40, 'Kırşehir', 39.15, 34.16), Sehir(41, 'Kocaeli', 40.77, 29.92), Sehir(42, 'Konya', 37.87, 32.48),
  Sehir(43, 'Kütahya', 39.42, 29.98), Sehir(44, 'Malatya', 38.35, 38.31), Sehir(45, 'Manisa', 38.61, 27.43),
  Sehir(46, 'Kahramanmaraş', 37.58, 36.94), Sehir(47, 'Mardin', 37.31, 40.74), Sehir(48, 'Muğla', 37.22, 28.36),
  Sehir(49, 'Muş', 38.75, 41.49), Sehir(50, 'Nevşehir', 38.62, 34.71), Sehir(51, 'Niğde', 37.97, 34.68),
  Sehir(52, 'Ordu', 40.98, 37.88), Sehir(53, 'Rize', 41.02, 40.52), Sehir(54, 'Sakarya', 40.78, 30.40),
  Sehir(55, 'Samsun', 41.29, 36.33), Sehir(56, 'Siirt', 37.93, 41.94), Sehir(57, 'Sinop', 42.03, 35.15),
  Sehir(58, 'Sivas', 39.75, 37.02), Sehir(59, 'Tekirdağ', 40.98, 27.51), Sehir(60, 'Tokat', 40.31, 36.55),
  Sehir(61, 'Trabzon', 41.00, 39.72), Sehir(62, 'Tunceli', 39.11, 39.55), Sehir(63, 'Şanlıurfa', 37.16, 38.79),
  Sehir(64, 'Uşak', 38.68, 29.41), Sehir(65, 'Van', 38.49, 43.38), Sehir(66, 'Yozgat', 39.82, 34.81),
  Sehir(67, 'Zonguldak', 41.45, 31.79), Sehir(68, 'Aksaray', 38.37, 34.03), Sehir(69, 'Bayburt', 40.26, 40.23),
  Sehir(70, 'Karaman', 37.18, 33.22), Sehir(71, 'Kırıkkale', 39.85, 33.51), Sehir(72, 'Batman', 37.88, 41.13),
  Sehir(73, 'Şırnak', 37.52, 42.46), Sehir(74, 'Bartın', 41.63, 32.34), Sehir(75, 'Ardahan', 41.11, 42.70),
  Sehir(76, 'Iğdır', 39.92, 44.05), Sehir(77, 'Yalova', 40.65, 29.27), Sehir(78, 'Karabük', 41.20, 32.63),
  Sehir(79, 'Kilis', 36.72, 37.12), Sehir(80, 'Osmaniye', 37.07, 36.25), Sehir(81, 'Düzce', 40.84, 31.16),
];

class Sehirler {
  static final secili = ValueNotifier<Sehir>(iller[41]); // Konya
  static bool secildi = false;

  static Future<void> yukle() async {
    final p = await SharedPreferences.getInstance();
    final k = p.getInt('il');
    if (k != null && k >= 1 && k <= 81) {
      secili.value = iller[k - 1];
      secildi = true;
    }
  }

  static Future<void> sec(Sehir s) async {
    if (s.veriVar) await Veri.yukle(s.plaka);
    secili.value = s;
    secildi = true;
    final p = await SharedPreferences.getInstance();
    await p.setInt('il', s.plaka);
  }

  /// Konuma en yakın il merkezi (yaklaşık; sınıra yakınsan elle seçebilirsin).
  static Future<Sehir?> konumdanBul() async {
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) return null;
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
    );
    Sehir? en;
    var enAz = double.infinity;
    for (final s in iller) {
      final m = mesafe(p.latitude, p.longitude, s.lat, s.lng);
      if (m < enAz) { enAz = m; en = s; }
    }
    return en;
  }
}

/// İl seçme penceresi: arama + "konumumdan bul".
Future<Sehir?> sehirSec(BuildContext context, {bool ilk = false}) {
  return showModalBottomSheet<Sehir>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !ilk,
    enableDrag: !ilk,
    builder: (_) => _SehirListesi(ilk: ilk),
  );
}

class _SehirListesi extends StatefulWidget {
  final bool ilk;
  const _SehirListesi({required this.ilk});
  @override
  State<_SehirListesi> createState() => _SehirListesiState();
}

class _SehirListesiState extends State<_SehirListesi> {
  String _q = '';
  bool _ariyor = false;
  String? _mesaj;

  Future<void> _konum() async {
    setState(() { _ariyor = true; _mesaj = null; });
    try {
      final s = await Sehirler.konumdanBul();
      if (!mounted) return;
      if (s == null) {
        setState(() => _mesaj = 'Konum izni verilmedi. İlini listeden seçebilirsin.');
      } else {
        await Sehirler.sec(s);
        if (mounted) Navigator.pop(context, s);
      }
    } catch (_) {
      if (mounted) setState(() => _mesaj = 'Konum alınamadı. İlini listeden seçebilirsin.');
    } finally {
      if (mounted) setState(() => _ariyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = kucuk(_q.trim());
    final liste = iller.where((s) => q.isEmpty || kucuk(s.ad).contains(q) || s.kod == q.padLeft(2, '0')).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * .85,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.ilk ? 'Hangi ildesin?' : 'İl seç', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            const Text('Konya ve İzmir\'de resmi hat ve durak verisi var. Diğer illerde yolcuların paylaştığı canlı bilgiler gösterilir.',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _ariyor ? null : _konum,
              icon: _ariyor
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: const Text('Konumumdan bul'),
            ),
            if (_mesaj != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_mesaj!)),
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'İl adı veya plaka: İzmir, 35…'),
              onChanged: (v) => setState(() => _q = v),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: liste.length,
            itemBuilder: (_, i) {
              final s = liste[i];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: s.veriVar ? const Color(0xFFFFC107) : null,
                  child: Text(s.kod, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
                title: Text(s.ad),
                subtitle: Text(s.veriVar ? 'Resmi hat ve durak verisi var' : 'Yolcu paylaşımlarıyla'),
                selected: s.plaka == Sehirler.secili.value.plaka,
                onTap: () async {
                  await Sehirler.sec(s);
                  if (context.mounted) Navigator.pop(context, s);
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
