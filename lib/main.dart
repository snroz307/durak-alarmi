import 'package:flutter/material.dart';

import 'alarm.dart';
import 'ekranlar/ariza.dart';
import 'ekranlar/bekle.dart';
import 'ekranlar/yogunluk.dart';
import 'ekranlar/yolculuk.dart';
import 'ekranlar/topluluk.dart';
import 'veri.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Veri.yukle();
  await Alarm.baslat();
  runApp(const Uygulama());
}

class Uygulama extends StatelessWidget {
  const Uygulama({super.key});

  @override
  Widget build(BuildContext context) {
    const kirmizi = Color(0xFFE4002B);
    return MaterialApp(
      title: 'Durak Alarmı',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: kirmizi, useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: kirmizi, brightness: Brightness.dark, useMaterial3: true),
      home: const AnaSayfa(),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  const AnaSayfa({super.key});
  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  int _sekme = 0;
  static const _ekranlar = [YolculukEkrani(), BekleEkrani(), YogunlukEkrani(), ToplulukEkrani(), ArizaEkrani()];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _sekme, children: _ekranlar)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _sekme,
        onDestinationSelected: (i) => setState(() => _sekme = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.alarm), label: 'Alarm'),
          NavigationDestination(icon: Icon(Icons.departure_board), label: 'Bekle'),
          NavigationDestination(icon: Icon(Icons.groups), label: 'Yoğunluk'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), label: 'Topluluk'),
          NavigationDestination(icon: Icon(Icons.report_problem_outlined), label: 'Arıza'),
        ],
      ),
    );
  }
}
