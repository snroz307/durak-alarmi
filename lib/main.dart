import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alarm.dart';
import 'ekranlar/ariza.dart';
import 'ekranlar/bekle.dart';
import 'ekranlar/giris.dart';
import 'ekranlar/harita.dart';
import 'ekranlar/kitle.dart';
import 'ekranlar/kvkk.dart';
import 'ekranlar/otobusum_ekrani.dart';
import 'ekranlar/topluluk.dart';
import 'ekranlar/yogunluk.dart';
import 'ekranlar/yonetici.dart';
import 'ekranlar/yolculuk.dart';
import 'hesap.dart';
import 'otobusum.dart';
import 'paylasim.dart';
import 'sehir.dart';
import 'sunucu.dart';
import 'veri.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Sehirler.yukle();
  final il = Sehirler.secili.value;
  await Veri.yukle(il.veriVar ? il.plaka : 42);
  await Alarm.baslat();
  await Hesap.yukle();
  await Otobusum.yukle();
  // Yönetici mi? Giriş/çıkışta yeniden kontrol edilir (açılışı bekletmez)
  Hesap.durum.addListener(Sunucu.yoneticiKontrol);
  Sunucu.yoneticiKontrol();
  runApp(const Uygulama());
}

// Marka renkleri (simgeyle aynı)
const sari = Color(0xFFFFC107);
const koyu = Color(0xFF1A1A1A);
const kirmizi = Color(0xFFE4002B);

ThemeData _tema(Brightness b) {
  final acik = b == Brightness.light;
  final zemin = acik ? const Color(0xFFF5F3EE) : const Color(0xFF111111);
  final kart = acik ? Colors.white : const Color(0xFF1E1E1E);
  final cizgi = acik ? const Color(0xFFE8E3D8) : const Color(0xFF2C2C2C);
  final yazi = acik ? koyu : const Color(0xFFF2F2F2);

  final renk = ColorScheme.fromSeed(seedColor: sari, brightness: b).copyWith(
    primary: acik ? koyu : sari,
    onPrimary: acik ? Colors.white : koyu,
    primaryContainer: acik ? const Color(0xFFFFE8A3) : const Color(0xFF3A3000),
    onPrimaryContainer: acik ? koyu : sari,
    secondary: sari,
    onSecondary: koyu,
    secondaryContainer: sari,
    onSecondaryContainer: koyu,
    tertiary: kirmizi,
    error: kirmizi,
    surface: zemin,
    onSurface: yazi,
    surfaceContainerLowest: kart,
    surfaceContainerLow: kart,
    surfaceContainer: kart,
    surfaceContainerHigh: acik ? const Color(0xFFF0ECE3) : const Color(0xFF262626),
    surfaceContainerHighest: acik ? const Color(0xFFEAE5DA) : const Color(0xFF2E2E2E),
    outlineVariant: cizgi,
  );

  final temel = ThemeData(useMaterial3: true, colorScheme: renk, brightness: b);
  final yazilar = temel.textTheme.copyWith(
    displayLarge: temel.textTheme.displayLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1.5),
    headlineMedium: temel.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.6),
    headlineSmall: temel.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
    titleLarge: temel.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    titleMedium: temel.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
  );
  final yuvarlak = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

  return temel.copyWith(
    scaffoldBackgroundColor: zemin,
    textTheme: yazilar,
    cardTheme: CardThemeData(
      color: kart,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: cizgi)),
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: acik ? koyu : sari,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      titleTextStyle: yazilar.titleMedium?.copyWith(color: yazi),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: yuvarlak,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: yuvarlak,
        side: BorderSide(color: acik ? koyu : sari, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: acik ? koyu : sari,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: sari,
        selectedForegroundColor: koyu,
        side: BorderSide(color: cizgi),
        shape: yuvarlak,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kart,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cizgi)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cizgi)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: acik ? koyu : sari, width: 2)),
    ),
    chipTheme: temel.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: cizgi),
      selectedColor: sari,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: yazi,
      unselectedLabelColor: yazi.withValues(alpha: 0.55),
      indicatorColor: kirmizi,
      dividerColor: Colors.transparent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: koyu,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: acik ? koyu : sari),
    dividerTheme: DividerThemeData(color: cizgi),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: koyu,
      surfaceTintColor: Colors.transparent,
      indicatorColor: sari,
      height: 70,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? koyu : Colors.white70,
          )),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? sari : Colors.white70,
          )),
    ),
  );
}

class Uygulama extends StatelessWidget {
  const Uygulama({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'İnecekVar',
      debugShowCheckedModeBanner: false,
      theme: _tema(Brightness.light),
      darkTheme: _tema(Brightness.dark),
      home: const Acilis(),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  const AnaSayfa({super.key});

  /// Seçili alt sekme (ekranlar arası geçiş için)
  static final sekme = ValueNotifier<int>(0);

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  static const _altBaslik = ['Durak alarmı', 'Otobüs bekle', 'Canlı harita', 'Hat yoğunluğu', 'Yolcular ne diyor?'];

  @override
  void initState() {
    super.initState();
    // İlk açılışta il sorulur (konumdan bulunabilir)
    if (!Sehirler.secildi) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final s = await sehirSec(context, ilk: true);
        if (s == null) await Sehirler.sec(Sehirler.secili.value);
      });
    }
  }

  Widget _ekran(int i, Sehir s) {
    switch (i) {
      case 0:
        return const YolculukEkrani(); // verisi olmayan illerde yolcu duraklarıyla çalışır
      case 1:
        return s.veriVar ? const BekleEkrani() : const KitleBekleEkrani();
      case 2:
        return const HaritaEkrani();
      case 3:
        return const YogunlukEkrani();
      default:
        return const ToplulukEkrani();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Sarı başlığın üstünde saat ve pil simgeleri koyu görünsün
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: ValueListenableBuilder<int>(
        valueListenable: AnaSayfa.sekme,
        builder: (context, sekme, _) => ValueListenableBuilder<Sehir>(
          valueListenable: Sehirler.secili,
          builder: (context, sehir, _) => Scaffold(
            body: Column(children: [
              _Baslik(altBaslik: _altBaslik[sekme], sehir: sehir),
              Expanded(
                child: IndexedStack(
                  index: sekme,
                  children: [for (var i = 0; i < 5; i++) KeyedSubtree(key: ValueKey('${sehir.veriVar ? sehir.plaka : 0}-$i'), child: _ekran(i, sehir))],
                ),
              ),
            ]),
            bottomNavigationBar: NavigationBar(
              selectedIndex: sekme,
              onDestinationSelected: (i) => AnaSayfa.sekme.value = i,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.alarm_outlined), selectedIcon: Icon(Icons.alarm), label: 'Alarm'),
                NavigationDestination(
                    icon: Icon(Icons.departure_board_outlined), selectedIcon: Icon(Icons.departure_board), label: 'Bekle'),
                NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Harita'),
                NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Yoğunluk'),
                NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: 'Topluluk'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Resmi durak verisi olmayan illerde alarm/bekleme sekmeleri yerine gösterilir.
class _VeriYok extends StatelessWidget {
  final String ozellik;
  const _VeriYok(this.ozellik);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = Sehirler.secili.value;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('$ozellik ${s.ad}\'da henüz yok', style: t.headlineSmall),
      const SizedBox(height: 10),
      Text(
        '${s.ad} için resmi durak ve hat verisi henüz uygulamada bulunmuyor. Veri eklendiğinde bu özellik açılacak.\n\n'
        'Bu sırada yolcuların canlı paylaştığı otobüsleri haritada görebilir, sen de otobüsteyken '
        'konumunu paylaşarak diğer yolculara yardım edebilirsin.',
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: () => AnaSayfa.sekme.value = 2,
        icon: const Icon(Icons.map),
        label: const Text('Canlı haritaya git'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () => sehirSec(context),
        icon: const Icon(Icons.place),
        label: const Text('İl değiştir'),
      ),
    ]);
  }
}

// Her ekranın üstündeki sarı marka şeridi
class _Baslik extends StatelessWidget {
  const _Baslik({required this.altBaslik, required this.sehir});
  final String altBaslik;
  final Sehir sehir;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: sari,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 10, 14),
          child: Row(children: [
            const _Logo(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('İnecekVar',
                    style: TextStyle(color: koyu, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(altBaslik,
                      key: ValueKey(altBaslik),
                      style: const TextStyle(color: Color(0xFF5A4A00), fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => sehirSec(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: koyu, borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.place, size: 15, color: sari),
                  const SizedBox(width: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: Text(sehir.ad,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                  const Icon(Icons.expand_more, size: 16, color: Colors.white70),
                ]),
              ),
            ),
            ValueListenableBuilder<Kullanici?>(
              valueListenable: Hesap.durum,
              builder: (context, k, _) => IconButton(
                tooltip: 'Hesabım',
                onPressed: () => _hesapMenusu(context),
                icon: CircleAvatar(
                  radius: 16,
                  backgroundColor: koyu,
                  child: k?.takmaAd != null
                      ? Text(k!.takmaAd!.substring(0, 1).toUpperCase(),
                          style: const TextStyle(color: sari, fontWeight: FontWeight.w900))
                      : const Icon(Icons.person, size: 18, color: sari),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

void _sayfaAc(BuildContext context, String baslik, Widget govde) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(appBar: AppBar(title: Text(baslik)), body: govde),
  ));
}

/// Hesap, arıza bildirimi, KVKK ve hesap silme menüsü.
void _hesapMenusu(BuildContext context) {
  final k = Hesap.durum.value;
  showModalBottomSheet(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.account_circle),
          title: Text(k == null ? 'Giriş yap / Kayıt ol' : (k.takmaAd ?? 'Adını ve soyadını yaz')),
          subtitle: Text(k == null ? 'Paylaşım yapmak için' : k.eposta),
          onTap: () {
            Navigator.pop(ctx);
            if (!Hesap.hazir) girisGerekli(context);
          },
        ),
        if (Sunucu.yonetici.value)
          ListTile(
            leading: const Icon(Icons.shield, color: kirmizi),
            title: const Text('Yönetici paneli', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Şikâyet edilen paylaşımlar'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const YoneticiEkrani()));
            },
          ),
        ListTile(
          leading: const Icon(Icons.directions_bus_filled),
          title: const Text('Otobüsümü özelleştir'),
          subtitle: const Text('Haritada konumunda görünen otobüs'),
          onTap: () {
            Navigator.pop(ctx);
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OtobusumEkrani()));
          },
        ),
        ListTile(
          leading: const Icon(Icons.report_problem_outlined),
          title: const Text('Arıza bildir'),
          onTap: () {
            Navigator.pop(ctx);
            _sayfaAc(context, 'Arıza bildir', const ArizaEkrani());
          },
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('KVKK Aydınlatma Metni'),
          onTap: () {
            Navigator.pop(ctx);
            kvkkAc(context);
          },
        ),
        if (k != null) ...[
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Çıkış yap'),
            onTap: () async {
              Navigator.pop(ctx);
              await Paylasim.durdur();
              await Hesap.cikis();
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: kirmizi),
            title: const Text('Hesabımı ve verilerimi sil', style: TextStyle(color: kirmizi)),
            onTap: () {
              Navigator.pop(ctx);
              _hesapSil(context);
            },
          ),
        ],
        ]),
      ),
    ),
  );
}

Future<void> _hesapSil(BuildContext context) async {
  final evet = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Hesabın silinsin mi?'),
      content: const Text(
          'Hesabın, adın soyadın ve bütün paylaşımların kalıcı olarak silinir. Bu işlem geri alınamaz.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kirmizi, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Kalıcı olarak sil'),
        ),
      ],
    ),
  );
  if (evet != true || !context.mounted) return;
  final m = ScaffoldMessenger.of(context);
  try {
    await Paylasim.durdur();
    await Hesap.hesapSil();
    m.showSnackBar(const SnackBar(content: Text('Hesabın ve bütün verilerin silindi.')));
  } on SunucuHatasi catch (e) {
    m.showSnackBar(SnackBar(content: Text(e.mesaj)));
  } catch (_) {
    m.showSnackBar(const SnackBar(content: Text('Silinemedi, internetini kontrol edip tekrar dene.')));
  }
}

// Küçük uygulama logosu: siyah kare içinde sarı otobüs, köşede kırmızı alarm noktası
class _Logo extends StatelessWidget {
  const _Logo({this.boyut = 42});
  final double boyut;

  @override
  Widget build(BuildContext context) {
    final k = boyut / 42;
    return SizedBox(
      width: boyut,
      height: boyut,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: boyut,
          height: boyut,
          decoration: BoxDecoration(color: koyu, borderRadius: BorderRadius.circular(12 * k)),
          child: Icon(Icons.directions_bus_filled, color: sari, size: 26 * k),
        ),
        Positioned(
          top: -3 * k,
          right: -3 * k,
          child: Container(
            width: 14 * k,
            height: 14 * k,
            decoration: BoxDecoration(
                color: kirmizi, shape: BoxShape.circle, border: Border.all(color: sari, width: 2 * k)),
            child: Icon(Icons.notifications, size: 8 * k, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}

// Açılış ekranı: logo büyüyerek gelir, ad ve slogan belirir, sonra ana sayfaya geçilir
class Acilis extends StatefulWidget {
  const Acilis({super.key});
  @override
  State<Acilis> createState() => _AcilisState();
}

class _AcilisState extends State<Acilis> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final Animation<double> _logo = CurvedAnimation(parent: _c, curve: const Interval(0, 0.55, curve: Curves.elasticOut));
  late final Animation<double> _yazi = CurvedAnimation(parent: _c, curve: const Interval(0.35, 0.75, curve: Curves.easeOut));
  late final Animation<double> _slogan = CurvedAnimation(parent: _c, curve: const Interval(0.6, 1, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2100), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => const AnaSayfa(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: sari,
        body: Stack(children: [
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ScaleTransition(scale: _logo, child: const _Logo(boyut: 110)),
              const SizedBox(height: 26),
              FadeTransition(
                opacity: _yazi,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(_yazi),
                  child: const Text('İnecekVar',
                      style: TextStyle(color: koyu, fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
                ),
              ),
              const SizedBox(height: 8),
              FadeTransition(
                opacity: _slogan,
                child: const Text('Uyu, durağını kaçırma.',
                    style: TextStyle(color: Color(0xFF5A4A00), fontSize: 17, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FadeTransition(
              opacity: _slogan,
              child: Container(
                height: 90,
                decoration: const BoxDecoration(color: Color(0xFFE0A800)),
                alignment: Alignment.center,
                child: const SafeArea(
                  top: false,
                  child: Text('akıllı yolcu bilgilendirme',
                      style: TextStyle(color: koyu, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
