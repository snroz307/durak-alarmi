import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../sunucu.dart';
import 'giris.dart';
import 'secici.dart';

const dolulukRenkleri = [Colors.grey, Color(0xFF1F9D55), Color(0xFFE8A100), Color(0xFFE4002B), Color(0xFF8B0000)];
const _aciklama = ['', 'Oturacak çok yer var', 'Ayakta birkaç kişi var', 'Ayakta çok kişi var', 'Binmek bile zor'];

/// "Otobüste misin?" → doluluk seç → konumla doğrula → gönder.
/// Başarılı olursa bildirilen hat numarasını döner.
Future<String?> dolulukBildir(BuildContext context, {String? hat}) async {
  if (!await girisGerekli(context)) return null;
  if (!context.mounted) return null;
  hat ??= await hatNoSec(context, baslik: 'Hangi otobüstesin?');
  if (hat == null || !context.mounted) return null;

  final deger = await showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Şu an $hat otobüsünde misin?', style: Theme.of(ctx).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'Doğru bilgi için otobüste olduğunu konumunla doğruluyoruz. Konumun yalnızca bu kontrol için '
          'kullanılır ve kaydedilmez. Bildirimin 20 dakika görünür.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 14),
        Text('Otobüs ne kadar dolu?', style: Theme.of(ctx).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (var i = 1; i <= 4; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(backgroundColor: dolulukRenkleri[i], radius: 10),
              title: Text(dolulukAdlari[i]),
              subtitle: Text(_aciklama[i]),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(ctx, i),
            ),
          ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hayır, otobüste değilim')),
      ]),
    ),
  );
  if (deger == null || !context.mounted) return null;

  final mesaj = ScaffoldMessenger.of(context);
  mesaj.showSnackBar(const SnackBar(content: Text('Konumun doğrulanıyor…'), duration: Duration(seconds: 20)));
  try {
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
      throw const SunucuHatasi('Doğrulama için konum izni gerekli. Ayarlar → İnecekVar → Konum.');
    }
    final Position p;
    try {
      p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
    } catch (_) {
      throw const SunucuHatasi('Konumun alınamadı. Açık bir yerde tekrar dene.');
    }
    final dogrulandi = await Sunucu.dolulukBildir(
      hat: hat,
      deger: deger,
      lat: p.latitude,
      lng: p.longitude,
      dogruluk: p.accuracy,
    );
    mesaj.hideCurrentSnackBar();
    mesaj.showSnackBar(SnackBar(
      content: Text(dogrulandi
          ? '✓ Doğrulandı. Teşekkürler! $hat: ${dolulukAdlari[deger]}'
          : 'Teşekkürler! Bildirimin alındı. Bu ilde güzergâh verisi olmadığı için yakındaki yolcularla '
              'karşılaştırılarak değerlendirilecek.'),
    ));
    return hat;
  } on SunucuHatasi catch (e) {
    mesaj.hideCurrentSnackBar();
    mesaj.showSnackBar(SnackBar(content: Text(e.mesaj), duration: const Duration(seconds: 6)));
  } catch (_) {
    mesaj.hideCurrentSnackBar();
    mesaj.showSnackBar(const SnackBar(content: Text('Gönderilemedi, internetini kontrol et.')));
  }
  return null;
}
