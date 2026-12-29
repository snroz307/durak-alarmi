import 'dart:async';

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
  mesaj.showSnackBar(const SnackBar(
      content: Text('Otobüste olduğun doğrulanıyor… Telefonu elinde tut, en fazla 25 saniye sürer.'),
      duration: Duration(seconds: 40)));
  try {
    final iz = await hareketIzi();
    final dogrulandi = await Sunucu.dolulukBildir(hat: hat, deger: deger, iz: iz);
    mesaj.hideCurrentSnackBar();
    mesaj.showSnackBar(SnackBar(
      content: Text(dogrulandi
          ? '✓ Doğrulandı. Teşekkürler! $hat: ${dolulukAdlari[deger]}'
          : 'Teşekkürler! Bildirimin alındı, ama bu hat için henüz yeterli yolcu verisi olmadığından '
              'otobüste olduğun doğrulanamadı; tahminde daha düşük ağırlıkla sayılacak.'),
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

/// Otobüste olduğunu anlamak için ~25 sn boyunca konum örnekleri toplar.
/// Her örnek: [enlem, boylam, doğruluk(m), hız(m/sn), zaman(ms)]. Sunucuda yalnızca kontrol için kullanılır, kaydedilmez.
/// Hareket açıkça görülünce (60 m yer değiştirme ya da araç hızı) erken biter.
Future<List<List<num>>> hareketIzi() async {
  var izin = await Geolocator.checkPermission();
  if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
  if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
    throw const SunucuHatasi('Otobüste olduğunu doğrulamak için konum izni gerekli. Ayarlar → İnecekVar → Konum.');
  }
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const SunucuHatasi('Telefonunun konum servisi kapalı. Açıp tekrar dene.');
  }
  final ornekler = <Position>[];
  final bitti = Completer<void>();
  final baslangic = DateTime.now();

  bool yeterli() {
    if (ornekler.length < 3) return false;
    if (DateTime.now().difference(baslangic).inSeconds < 8) return false;
    final ilk = ornekler.first;
    final enUzak = ornekler
        .map((p) => Geolocator.distanceBetween(ilk.latitude, ilk.longitude, p.latitude, p.longitude))
        .reduce((a, b) => a > b ? a : b);
    final hizli = ornekler.where((p) => p.speed >= 4).length >= 2;
    return enUzak >= 80 || hizli;
  }

  void ekle(Position p) {
    if (p.accuracy > 80) return; // bulanık ölçümleri at
    ornekler.add(p);
    if (yeterli() && !bitti.isCompleted) bitti.complete();
  }

  final abone = Geolocator.getPositionStream(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 0),
  ).listen(ekle, onError: (_) {});
  // Hareketsizken bazı telefonlar akışta yeni konum vermez: 4 sn'de bir ayrıca sor
  final zamanlayici = Timer.periodic(const Duration(seconds: 4), (_) async {
    try {
      ekle(await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 4))));
    } catch (_) {}
  });
  await Future.any([bitti.future, Future.delayed(const Duration(seconds: 25))]);
  await abone.cancel();
  zamanlayici.cancel();

  if (ornekler.length < 3) {
    throw const SunucuHatasi('Konumun alınamadı. Açık bir yerde (pencere kenarında) tekrar dene.');
  }
  return [
    for (final p in ornekler)
      [p.latitude, p.longitude, p.accuracy, p.speed < 0 ? 0 : p.speed, p.timestamp.millisecondsSinceEpoch],
  ];
}
