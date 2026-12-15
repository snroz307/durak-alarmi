import 'package:flutter/material.dart';

import '../veri.dart';

/// Aramalı hat seçici. Hat no, hat adı ya da duraktan geçen hatları bulur.
Future<Hat?> hatSec(BuildContext context) {
  return showModalBottomSheet<Hat>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AramaListesi<Hat>(
      ipucu: 'Hat no, hat adı veya durak: 114, Sille, Konevi…',
      ogeler: Veri.hatlar,
      eslesir: (h, q) =>
          kucuk(h.id).startsWith(q) ||
          kucuk(h.ad).contains(q) ||
          h.duraklar.any((d) => kucuk(d.ad).contains(q)),
      baslik: (h) => '${h.id} · ${h.ad}',
      altBaslik: (h) => '${h.ozet} · ${h.duraklar.length} durak',
    ),
  );
}

/// Aramalı durak seçici (seçilen hattın durakları, ATUS sırasıyla).
Future<int?> durakSec(BuildContext context, Hat hat) {
  final sira = List<int>.generate(hat.duraklar.length, (i) => i);
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AramaListesi<int>(
      ipucu: 'Durak ara: Konevi, Kültürpark…',
      ogeler: sira,
      eslesir: (i, q) => kucuk(hat.duraklar[i].etiket).contains(q),
      baslik: (i) => hat.duraklar[i].ad,
      altBaslik: (i) => '${i + 1}. durak · kod ${hat.duraklar[i].kod.toUpperCase()}',
    ),
  );
}

class _AramaListesi<T> extends StatefulWidget {
  final String ipucu;
  final List<T> ogeler;
  final bool Function(T, String) eslesir;
  final String Function(T) baslik;
  final String Function(T) altBaslik;
  const _AramaListesi({
    required this.ipucu,
    required this.ogeler,
    required this.eslesir,
    required this.baslik,
    required this.altBaslik,
  });

  @override
  State<_AramaListesi<T>> createState() => _AramaListesiState<T>();
}

class _AramaListesiState<T> extends State<_AramaListesi<T>> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final liste = _q.isEmpty ? widget.ogeler : widget.ogeler.where((o) => widget.eslesir(o, _q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.ipucu,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _q = kucuk(v.trim())),
            ),
          ),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: Text('Eşleşen sonuç yok'))
                : ListView.builder(
                    itemCount: liste.length,
                    itemBuilder: (_, i) => ListTile(
                      title: Text(widget.baslik(liste[i])),
                      subtitle: Text(widget.altBaslik(liste[i]), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.pop(context, liste[i]),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}
