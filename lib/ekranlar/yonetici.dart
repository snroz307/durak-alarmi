import 'package:flutter/material.dart';

import '../sunucu.dart';

const _kirmizi = Color(0xFFE4002B);

/// Yönetici paneli: şikâyet edilen paylaşımlar. Kaldır ya da "uygun" deyip şikâyetleri temizle.
class YoneticiEkrani extends StatefulWidget {
  const YoneticiEkrani({super.key});
  @override
  State<YoneticiEkrani> createState() => _YoneticiEkraniState();
}

class _YoneticiEkraniState extends State<YoneticiEkrani> {
  List<Bildirilen>? _liste;
  String? _hata;
  final _islemde = <int>{};

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    setState(() => _hata = null);
    try {
      final l = await Sunucu.bildirilenler();
      if (mounted) setState(() => _liste = l);
    } on SunucuHatasi catch (e) {
      if (mounted) setState(() => _hata = e.mesaj);
    } catch (_) {
      if (mounted) setState(() => _hata = 'Liste alınamadı, internetini kontrol et.');
    }
  }

  Future<void> _islem(Bildirilen b, bool sil) async {
    setState(() => _islemde.add(b.id));
    final m = ScaffoldMessenger.of(context);
    try {
      if (sil) {
        await Sunucu.yoneticiSil(b.id);
      } else {
        await Sunucu.yoneticiTemizle(b.id);
      }
      m.showSnackBar(SnackBar(content: Text(sil ? 'Paylaşım kaldırıldı.' : 'Şikâyetler temizlendi, paylaşım yayında.')));
      setState(() => _liste?.removeWhere((x) => x.id == b.id));
    } on SunucuHatasi catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.mesaj)));
    } catch (_) {
      m.showSnackBar(const SnackBar(content: Text('İşlem yapılamadı.')));
    } finally {
      if (mounted) setState(() => _islemde.remove(b.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _liste;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yönetici paneli'),
        actions: [IconButton(onPressed: _yukle, icon: const Icon(Icons.refresh), tooltip: 'Yenile')],
      ),
      body: _hata != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_hata!, textAlign: TextAlign.center)))
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _yukle,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    const Text(
                      'Şikâyet edilen paylaşımlar burada. 3 şikâyet alan paylaşım herkesten otomatik gizlenir; '
                      'sen kaldırabilir ya da uygunsa şikâyetleri temizleyip yayında bırakabilirsin. '
                      'Topluluk ekranında her paylaşımın menüsünde de "Kaldır (yönetici)" seçeneği var.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    if (l.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('Şikâyet edilen paylaşım yok. 🎉')),
                      ),
                    for (final b in l)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: b.sikayet >= 3 ? _kirmizi : const Color(0xFFE8A100),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text('${b.sikayet} şikâyet${b.sikayet >= 3 ? ' · gizli' : ''}',
                                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                              ),
                              Text(b.takmaAd, style: const TextStyle(fontWeight: FontWeight.w700)),
                              if (b.hat != null) Text('Hat ${b.hat}', style: const TextStyle(fontSize: 12)),
                              Text(once(b.zaman), style: const TextStyle(fontSize: 12)),
                            ]),
                            const SizedBox(height: 8),
                            Text(b.metin.isEmpty ? '(metinsiz ${b.tur})' : b.metin),
                            const SizedBox(height: 4),
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              TextButton.icon(
                                onPressed: _islemde.contains(b.id) ? null : () => _islem(b, false),
                                icon: const Icon(Icons.check),
                                label: const Text('Uygun, kalsın'),
                              ),
                              const SizedBox(width: 4),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: _kirmizi, foregroundColor: Colors.white),
                                onPressed: _islemde.contains(b.id) ? null : () => _islem(b, true),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Kaldır'),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
                ),
    );
  }
}
