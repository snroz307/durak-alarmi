import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../veri.dart';
import 'secici.dart';

/// Prototipte yorumlar telefonda saklanır. Gerçek sürümde bir sunucuya
/// (ör. Firebase Firestore) gönderilip herkesin görmesi sağlanır.
class YorumlarEkrani extends StatefulWidget {
  const YorumlarEkrani({super.key});
  @override
  State<YorumlarEkrani> createState() => _YorumlarEkraniState();
}

class _YorumlarEkraniState extends State<YorumlarEkrani> {
  static const _anahtar = 'yorumlar';
  Hat? _hat;
  int _puan = 0;
  final _metin = TextEditingController();
  List<Map<String, dynamic>> _tumu = [];

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_anahtar);
    if (s != null && mounted) {
      setState(() => _tumu = (jsonDecode(s) as List).cast<Map<String, dynamic>>());
    }
  }

  Future<void> _gonder() async {
    if (_hat == null || _puan == 0 || _metin.text.trim().isEmpty) return;
    _tumu.insert(0, {
      'h': _hat!.id,
      'p': _puan,
      'm': _metin.text.trim(),
      't': DateTime.now().toIso8601String(),
    });
    final p = await SharedPreferences.getInstance();
    await p.setString(_anahtar, jsonEncode(_tumu));
    setState(() { _metin.clear(); _puan = 0; });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final liste = _hat == null ? <Map<String, dynamic>>[] : _tumu.where((y) => y['h'] == _hat!.id).toList();
    final ort = liste.isEmpty ? null : liste.map((y) => y['p'] as int).reduce((a, b) => a + b) / liste.length;

    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Yolculuğun nasıldı?', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 16),
      Card(
        child: ListTile(
          leading: const Icon(Icons.directions_bus),
          title: Text(_hat == null ? 'Hat seç' : '${_hat!.id} · ${_hat!.ad}'),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final s = await hatSec(context);
            if (s != null) setState(() => _hat = s);
          },
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            iconSize: 36,
            onPressed: () => setState(() => _puan = i),
            icon: Icon(i <= _puan ? Icons.star : Icons.star_border, color: const Color(0xFFE8A100)),
          ),
      ]),
      TextField(
        controller: _metin,
        maxLength: 400,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Şoför, temizlik, sefer saatleri, klima…', border: OutlineInputBorder()),
      ),
      FilledButton(
        onPressed: _hat == null ? null : _gonder,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: const Text('Yorumu paylaş'),
      ),
      const SizedBox(height: 24),
      if (_hat != null) ...[
        Text(ort == null ? 'Bu hatta henüz yorum yok.' : '${ort.toStringAsFixed(1)} / 5 · ${liste.length} yorum',
            style: t.titleLarge),
        for (final y in liste)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('★' * (y['p'] as int), style: const TextStyle(color: Color(0xFFE8A100))),
            subtitle: Text(y['m'] as String),
            trailing: Text((y['t'] as String).substring(0, 10), style: const TextStyle(fontSize: 12)),
          ),
      ],
    ]);
  }
}
