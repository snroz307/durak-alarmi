// Kullanım: proje klasöründe önce `flutter create --org com.ornek --project-name durak_alarmi .`
// sonra `dart run kurulum/kur.dart` çalıştır.
// Android ve iOS ayar dosyalarına konum, arka plan ve bildirim izinlerini ekler.
import 'dart:io';

void main() {
  _android();
  _gradle();
  _ios();
  _appDelegate();
  _ad();
  print('\nTamam. Şimdi: flutter pub get  →  flutter run');
}

void _android() {
  final f = File('android/app/src/main/AndroidManifest.xml');
  if (!f.existsSync()) return print('! AndroidManifest.xml bulunamadı. Önce flutter create çalıştır.');
  var s = f.readAsStringSync();
  if (s.contains('FOREGROUND_SERVICE_LOCATION')) return print('= AndroidManifest zaten ayarlı');
  const izinler = '''
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
''';
  s = s.replaceFirst('<application', '$izinler    <application');
  // Alarm geldiğinde kilit ekranının üstünde açılabilsin
  s = s.replaceFirst('android:name=".MainActivity"',
      'android:name=".MainActivity"\n            android:showWhenLocked="true"\n            android:turnScreenOn="true"');
  f.writeAsStringSync(s);
  print('+ AndroidManifest.xml: izinler eklendi');
}

void _gradle() {
  final kts = File('android/app/build.gradle.kts');
  final groovy = File('android/app/build.gradle');
  if (kts.existsSync()) {
    var s = kts.readAsStringSync();
    if (s.contains('desugar_jdk_libs')) return print('= build.gradle.kts zaten ayarlı');
    s = s.replaceFirst('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true');
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n';
    kts.writeAsStringSync(s);
    print('+ build.gradle.kts: desugaring eklendi');
  } else if (groovy.existsSync()) {
    var s = groovy.readAsStringSync();
    if (s.contains('desugar_jdk_libs')) return print('= build.gradle zaten ayarlı');
    s = s.replaceFirst('compileOptions {', 'compileOptions {\n        coreLibraryDesugaringEnabled true');
    s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n";
    groovy.writeAsStringSync(s);
    print('+ build.gradle: desugaring eklendi');
  } else {
    print('! android/app/build.gradle(.kts) bulunamadı');
  }
}

void _ios() {
  final f = File('ios/Runner/Info.plist');
  if (!f.existsSync()) return print('- iOS klasörü yok, atlandı');
  var s = f.readAsStringSync();
  if (s.contains('NSLocationAlwaysAndWhenInUseUsageDescription')) return print('= Info.plist zaten ayarlı');
  const ek = '''
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>İneceğin durağa yaklaştığını anlamak için konumun kullanılır.</string>
	<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
	<string>Telefon kilitliyken de durağa yaklaştığında alarm çalabilmek için konumun arka planda kullanılır.</string>
	<key>NSCameraUsageDescription</key>
	<string>Arıza bildirimine fotoğraf eklemek için kamera kullanılır.</string>
	<key>UIBackgroundModes</key>
	<array>
		<string>location</string>
		<string>audio</string>
	</array>
''';
  final i = s.lastIndexOf('</dict>');
  s = s.substring(0, i) + ek + s.substring(i);
  f.writeAsStringSync(s);
  print('+ Info.plist: konum, arka plan ve kamera izinleri eklendi');
}

// iOS: uygulama açıkken de bildirimlerin görünmesi için (flutter_local_notifications önerisi)
void _appDelegate() {
  final f = File('ios/Runner/AppDelegate.swift');
  if (!f.existsSync()) return;
  var s = f.readAsStringSync();
  if (s.contains('UNUserNotificationCenter')) return print('= AppDelegate zaten ayarlı');
  // Flutter'ın eski ve yeni şablonlarında ortak olan satırdan hemen önce ekle
  const ret = 'return super.application(';
  if (!s.contains(ret)) return print('- AppDelegate farklı biçimde, atlandı');
  s = s.replaceFirst(ret, 'UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate\n    $ret');
  if (!s.contains('import UserNotifications')) s = 'import UserNotifications\n$s';
  f.writeAsStringSync(s);
  print('+ AppDelegate.swift: bildirim ayarı eklendi');
}

// Telefonda görünen uygulama adı
const uygulamaAdi = 'İnecekVar';
void _ad() {
  final plist = File('ios/Runner/Info.plist');
  if (plist.existsSync()) {
    var s = plist.readAsStringSync();
    for (final key in ['CFBundleDisplayName', 'CFBundleName']) {
      final r = RegExp('(<key>$key</key>\\s*<string>)[^<]*(</string>)');
      if (r.hasMatch(s)) {
        s = s.replaceFirstMapped(r, (m) => '${m[1]}$uygulamaAdi${m[2]}');
      } else {
        final i = s.lastIndexOf('</dict>');
        s = '${s.substring(0, i)}\t<key>$key</key>\n\t<string>$uygulamaAdi</string>\n${s.substring(i)}';
      }
    }
    plist.writeAsStringSync(s);
    print('+ Info.plist: uygulama adı $uygulamaAdi');
  }
  final man = File('android/app/src/main/AndroidManifest.xml');
  if (man.existsSync()) {
    final s = man.readAsStringSync().replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="$uygulamaAdi"');
    man.writeAsStringSync(s);
    print('+ AndroidManifest.xml: uygulama adı $uygulamaAdi');
  }
}
