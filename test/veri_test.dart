import 'package:durak_alarmi/veri.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mesafe hesabı', () {
    // Alaaddin ile Kültürpark arası yaklaşık 450 m
    final m = mesafe(37.8732783, 32.494155, 37.8737166, 32.4889667);
    expect(m, greaterThan(400));
    expect(m, lessThan(500));
  });
  test('Türkçe küçük harf', () => expect(kucuk('İSTİKLAL ILGIN'), 'istiklal ılgın'));
}
