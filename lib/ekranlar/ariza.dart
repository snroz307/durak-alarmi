import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../veri.dart';
import 'secici.dart';

/// Prototipte bildirimler telefonda saklanır. Gerçek sürümde sunucuya gönderilir,
/// belediye panelinden durumu "Ekibe iletildi / Çözüldü" diye güncellenir.
class ArizaEkrani extends StatefulWidget {
  const ArizaEkrani({super.key});
  @override
  State<ArizaEkrani> createState() => _ArizaEkraniState();
}

class _ArizaEkraniState extends State<ArizaEkrani> {
  static const _anahtar = 'arizalar';
  static const _turler = [
    'Klima / ısıtma', 'Kapı arızası', 'Kart okuyucu (validatör)', 'Durak ekranı',
    'Engelli rampası', 'Temizlik', 'Kırık koltuk / cam', 'Diğer',
  ];
  String _tur = _turler.first;
  Hat? _hat;
  int? _durak;
  String? _foto;
  final _metin = TextEditingController();
  List<Map<String, dynamic>> _tumu = [];
  String? _mesaj;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final s = p.getString(_anahtar);
      if (s != null && mounted) setState(() => _tumu = (jsonDecode(s) as List).cast<Map<String, dynamic>>());
    });
  }

  Future<void> _fotoCek() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 80);
    if (x != null) setState(() => _foto = x.path);
  }

  Future<void> _gonder() async {
    if (_metin.text.trim().isEmpty) { setState(() => _mesaj = 'Lütfen kısa bir açıklama yaz.'); return; }
    final kod = 'ARZ-${10000 + Random().nextInt(89999)}';
    _tumu.insert(0, {
      'k': kod, 'tur': _tur, 'hat': _hat?.id, 'durak': _durak == null ? null : _hat!.duraklar[_durak!].etiket,
      'm': _metin.text.trim(), 'foto': _foto, 's': 'Alındı', 't': DateTime.now().toIso8601String(),
    });
    final p = await SharedPreferences.getInstance();
    await p.setString(_anahtar, jsonEncode(_tumu));
    setState(() { _metin.clear(); _foto = null; _mesaj = 'Bildirimin alındı. Takip kodu: $kod'; });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Bir sorun mu var?', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in _turler)
          ChoiceChip(label: Text(x), selected: x == _tur, onSelected: (_) => setState(() => _tur = x)),
      ]),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.directions_bus),
          title: Text(_hat == null ? 'Hat (isteğe bağlı)' : '${_hat!.id} · ${_hat!.ad}'),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final s = await hatSec(context);
            if (s != null) setState(() { _hat = s; _durak = null; });
          },
        ),
      ),
      Card(
        child: ListTile(
          enabled: _hat != null,
          leading: const Icon(Icons.place),
          title: Text(_durak == null ? 'Durak (isteğe bağlı)' : _hat!.duraklar[_durak!].etiket),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final i = await durakSec(context, _hat!);
            if (i != null) setState(() => _durak = i);
          },
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _metin,
        maxLength: 400,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Ne oldu, ne zaman? Araç plakası biliyorsan yaz.', border: OutlineInputBorder()),
      ),
      Row(children: [
        OutlinedButton.icon(onPressed: _fotoCek, icon: const Icon(Icons.photo_camera), label: const Text('Fotoğraf çek')),
        const SizedBox(width: 12),
        if (_foto != null)
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(_foto!), width: 64, height: 64, fit: BoxFit.cover)),
      ]),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _gonder,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: const Text('Arızayı bildir'),
      ),
      if (_mesaj != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_mesaj!)),
      const SizedBox(height: 24),
      Text('Bildirimlerim', style: t.titleLarge),
      if (_tumu.isEmpty) const Text('Henüz bildirimin yok.'),
      for (final a in _tumu)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${a['tur']} · ${a['s']}'),
          subtitle: Text([a['k'], if (a['hat'] != null) 'Hat ${a['hat']}', if (a['durak'] != null) a['durak'], a['m']].join(' · ')),
        ),
    ]);
  }
}
