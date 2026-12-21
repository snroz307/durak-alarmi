import 'package:flutter/material.dart';

import '../otobusum.dart';

/// "Otobüsümü özelleştir": haritadaki konum işaretinin rengi, modeli, tabelası ve özel ismi.
class OtobusumEkrani extends StatefulWidget {
  const OtobusumEkrani({super.key});
  @override
  State<OtobusumEkrani> createState() => _OtobusumEkraniState();
}

class _OtobusumEkraniState extends State<OtobusumEkrani> {
  late OtobusAyar _a = Otobusum.ayar.value;
  late final _ad = TextEditingController(text: _a.ad);
  late final _tabela = TextEditingController(text: _a.tabela);

  @override
  void dispose() {
    _ad.dispose();
    _tabela.dispose();
    super.dispose();
  }

  void _degis(OtobusAyar yeni) {
    setState(() => _a = yeni);
    Otobusum.kaydet(yeni);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Otobüsümü özelleştir')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        // Önizleme: haritadaki gibi, büyük
        Container(
          height: 190,
          decoration: BoxDecoration(
            color: const Color(0xFFEFEDE6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDDDDDD)),
          ),
          child: Center(
            child: _a.nokta
                ? const Text('Haritada klasik mavi nokta görünecek')
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    OtobusCizimi(ayar: _a, genislik: 220),
                    const SizedBox(height: 6),
                    if (_a.ad.trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(12)),
                        child: Text(_a.ad.trim(),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                  ]),
          ),
        ),
        const SizedBox(height: 8),
        const Text('Haritada bulunduğun yerde bu otobüs görünür. Ayarlar yalnızca senin telefonunda durur; '
            'başka yolcular senin otobüsünü ya da verdiğin ismi görmez.',
            style: TextStyle(fontSize: 12.5)),
        const SizedBox(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Otobüs yerine mavi nokta kullan'),
          value: _a.nokta,
          onChanged: (v) => _degis(_a.kopya(nokta: v)),
        ),
        if (!_a.nokta) ...[
          const SizedBox(height: 8),
          Text('Otobüsünün adı', style: t.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _ad,
            maxLength: 14,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'ör. Sarı Kanarya, Gece Kuşu',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.edit),
            ),
            onChanged: (v) => _degis(_a.kopya(ad: v)),
          ),
          const SizedBox(height: 4),
          Text('Ön tabela', style: t.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _tabela,
            maxLength: 5,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: 'ör. 42, SADO',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.text_fields),
            ),
            onChanged: (v) => _degis(_a.kopya(tabela: v.toUpperCase())),
          ),
          const SizedBox(height: 4),
          Text('Model', style: t.titleMedium),
          const SizedBox(height: 10),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: Otobusum.modeller.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final secili = _a.model == i;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _degis(_a.kopya(model: i)),
                  child: Container(
                    width: 110,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: secili ? const Color(0x33FFC107) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: secili ? const Color(0xFF1A1A1A) : const Color(0xFFDDDDDD), width: secili ? 2 : 1),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      OtobusCizimi(ayar: _a.kopya(model: i, tabela: ''), genislik: 80),
                      const SizedBox(height: 6),
                      Text(Otobusum.modeller[i],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Text('Renk', style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (var i = 0; i < Otobusum.renkler.length; i++)
              Tooltip(
                message: Otobusum.renkler[i].$1,
                child: GestureDetector(
                  onTap: () => _degis(_a.kopya(renk: i)),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Otobusum.renkler[i].$2,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _a.renk == i ? const Color(0xFF1A1A1A) : const Color(0xFFCCCCCC),
                        width: _a.renk == i ? 3.5 : 1,
                      ),
                    ),
                    child: _a.renk == i
                        ? Icon(Icons.check,
                            color: Otobusum.renkler[i].$2.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                        : null,
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Tamam'),
        ),
      ]),
    );
  }
}
