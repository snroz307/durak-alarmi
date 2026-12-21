import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../alarm.dart';

/// Alarm ve Bekle ekranlarında ortak: uyarı türü (ses + titreşim / titreşim / ses) ve deneme düğmesi.
/// Seçim telefonda saklanır, iki ekranda da aynı ayar kullanılır.
class UyariSecici extends StatelessWidget {
  final UyariTuru secili;
  final ValueChanged<UyariTuru> degisti;
  const UyariSecici({super.key, required this.secili, required this.degisti});

  static Future<UyariTuru> oku() async {
    final p = await SharedPreferences.getInstance();
    final i = p.getInt('uyari_turu');
    return (i != null && i >= 0 && i < UyariTuru.values.length) ? UyariTuru.values[i] : UyariTuru.sesVeTitresim;
  }

  static Future<void> kaydet(UyariTuru t) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('uyari_turu', t.index);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Nasıl uyarılayım?', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<UyariTuru>(
        segments: const [
          ButtonSegment(value: UyariTuru.sesVeTitresim, icon: Icon(Icons.notifications_active), label: Text('Ses + titreşim')),
          ButtonSegment(value: UyariTuru.titresim, icon: Icon(Icons.vibration), label: Text('Titreşim')),
          ButtonSegment(value: UyariTuru.ses, icon: Icon(Icons.volume_up), label: Text('Ses')),
        ],
        selected: {secili},
        onSelectionChanged: (s) {
          kaydet(s.first);
          degisti(s.first);
        },
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => Alarm.dene(secili),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Uyarıyı 4 saniye dene'),
        ),
      ),
      ValueListenableBuilder<String?>(
        valueListenable: Alarm.sesHatasi,
        builder: (context, hata, _) => hata == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(hata, style: const TextStyle(color: Color(0xFFE4002B), fontSize: 12)),
              ),
      ),
      if (secili != UyariTuru.titresim)
        const Text(
          'Alarm çalarken ses düzeyi otomatik olarak en yükseğe çıkar, alarm bitince eski düzeyine döner. '
          'Telefon sessiz moddayken de çalar.',
          style: TextStyle(fontSize: 12),
        ),
    ]);
  }
}
