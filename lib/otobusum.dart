import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Haritada "buradasın" noktası yerine görünen kişisel otobüs.
/// Ayarlar yalnızca telefonda saklanır; başka kullanıcılar senin otobüsünü görmez.
class OtobusAyar {
  final String ad; // altında görünen özel isim (boş olabilir)
  final String tabela; // ön tabelada yazan kısa yazı (ör. "42", "SADO")
  final int renk; // Otobusum.renkler içindeki sıra
  final int model; // Otobusum.modeller içindeki sıra
  final bool nokta; // true ise klasik mavi nokta
  const OtobusAyar({this.ad = '', this.tabela = '', this.renk = 0, this.model = 0, this.nokta = false});

  OtobusAyar kopya({String? ad, String? tabela, int? renk, int? model, bool? nokta}) => OtobusAyar(
        ad: ad ?? this.ad,
        tabela: tabela ?? this.tabela,
        renk: renk ?? this.renk,
        model: model ?? this.model,
        nokta: nokta ?? this.nokta,
      );
}

class Otobusum {
  static final ayar = ValueNotifier<OtobusAyar>(const OtobusAyar());

  static const renkler = <(String, Color)>[
    ('Sarı', Color(0xFFFFC107)),
    ('Kırmızı', Color(0xFFE4002B)),
    ('Mavi', Color(0xFF1E88E5)),
    ('Yeşil', Color(0xFF2E9D4A)),
    ('Turuncu', Color(0xFFFB8C00)),
    ('Mor', Color(0xFF8E24AA)),
    ('Pembe', Color(0xFFEC407A)),
    ('Turkuaz', Color(0xFF00ACC1)),
    ('Siyah', Color(0xFF2B2B2B)),
    ('Beyaz', Color(0xFFF5F5F5)),
  ];

  static const modeller = <String>['Belediye otobüsü', 'Körüklü otobüs', 'Tramvay', 'Minibüs', 'Çift katlı'];

  static Future<void> yukle() async {
    try {
      final p = await SharedPreferences.getInstance();
      ayar.value = OtobusAyar(
        ad: p.getString('otobus_ad') ?? '',
        tabela: p.getString('otobus_tabela') ?? '',
        renk: (p.getInt('otobus_renk') ?? 0).clamp(0, renkler.length - 1),
        model: (p.getInt('otobus_model') ?? 0).clamp(0, modeller.length - 1),
        nokta: p.getBool('otobus_nokta') ?? false,
      );
    } catch (_) {}
  }

  static Future<void> kaydet(OtobusAyar a) async {
    ayar.value = a;
    final p = await SharedPreferences.getInstance();
    await p.setString('otobus_ad', a.ad);
    await p.setString('otobus_tabela', a.tabela);
    await p.setInt('otobus_renk', a.renk);
    await p.setInt('otobus_model', a.model);
    await p.setBool('otobus_nokta', a.nokta);
  }
}

/// Haritadaki konum işareti: kişisel otobüs (ya da istenirse klasik mavi nokta).
/// Marker boyutu: [BenIsareti.genislik] x [BenIsareti.yukseklik].
class BenIsareti extends StatelessWidget {
  static const double genislik = 110;
  static const double yukseklik = 70;
  final VoidCallback? onTap;
  const BenIsareti({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<OtobusAyar>(
      valueListenable: Otobusum.ayar,
      builder: (context, a, _) {
        final govde = a.nokta
            ? Center(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E88E5),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
                  ),
                ),
              )
            : Column(mainAxisSize: MainAxisSize.min, children: [
                OtobusCizimi(ayar: a, genislik: 62),
                if (a.ad.trim().isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(a.ad.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                  ),
              ]);
        return GestureDetector(onTap: onTap, child: Center(child: govde));
      },
    );
  }
}

/// Otobüsün yandan çizimi. Mavi hale, "bu sensin" anlamına gelir.
class OtobusCizimi extends StatelessWidget {
  final OtobusAyar ayar;
  final double genislik;
  const OtobusCizimi({super.key, required this.ayar, this.genislik = 62});

  @override
  Widget build(BuildContext context) {
    final oran = ayar.model == 4 ? 0.72 : (ayar.model == 3 ? 0.6 : 0.56);
    return SizedBox(
      width: genislik,
      height: genislik * oran,
      child: CustomPaint(painter: _OtobusRessami(ayar)),
    );
  }
}

class _OtobusRessami extends CustomPainter {
  final OtobusAyar a;
  _OtobusRessami(this.a);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final renk = Otobusum.renkler[a.renk].$2;
    final koyu = Color.lerp(renk, Colors.black, 0.35)!;
    final acik = renk.computeLuminance() > 0.6;
    final kenar = Paint()
      ..color = acik ? const Color(0xFF444444) : koyu
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.2, w * 0.025);
    final cam = Paint()..color = const Color(0xFFBFE3F7);
    final teker = Paint()..color = const Color(0xFF1A1A1A);
    final jant = Paint()..color = const Color(0xFFBDBDBD);

    // "Sen buradasın" halesi
    c.drawOval(Rect.fromCenter(center: Offset(w / 2, h * 0.94), width: w * 1.05, height: h * 0.32),
        Paint()..color = const Color(0x551E88E5));

    final tekerY = h * 0.84, tekerR = h * (a.model == 4 ? 0.12 : 0.15);
    final ust = a.model == 2 ? h * 0.26 : h * 0.2; // üstte tabela / pantograf için yer
    final alt = tekerY;
    RRect govde;
    if (a.model == 3) {
      // Minibüs: kısa, önü eğimli
      final yol = Path()
        ..moveTo(w * 0.06, alt)
        ..lineTo(w * 0.06, ust + h * 0.08)
        ..quadraticBezierTo(w * 0.06, ust, w * 0.16, ust)
        ..lineTo(w * 0.70, ust)
        ..lineTo(w * 0.94, ust + h * 0.32)
        ..lineTo(w * 0.94, alt)
        ..close();
      c.drawPath(yol, Paint()..color = renk);
      c.drawPath(yol, kenar);
      govde = RRect.fromLTRBR(w * 0.06, ust, w * 0.94, alt, Radius.circular(h * 0.08));
      // Camlar
      for (var i = 0; i < 3; i++) {
        final x = w * (0.12 + i * 0.18);
        c.drawRRect(RRect.fromLTRBR(x, ust + h * 0.1, x + w * 0.14, ust + h * 0.36, const Radius.circular(2)), cam);
      }
      final on = Path()
        ..moveTo(w * 0.68, ust + h * 0.1)
        ..lineTo(w * 0.78, ust + h * 0.1)
        ..lineTo(w * 0.88, ust + h * 0.36)
        ..lineTo(w * 0.68, ust + h * 0.36)
        ..close();
      c.drawPath(on, cam);
    } else {
      govde = RRect.fromLTRBR(w * 0.03, ust, w * 0.97, alt, Radius.circular(h * 0.12));
      c.drawRRect(govde, Paint()..color = renk);
      // Alt şerit
      c.drawRect(Rect.fromLTRB(w * 0.03, alt - h * 0.1, w * 0.97, alt - h * 0.04), Paint()..color = koyu.withValues(alpha: 0.55));
      c.drawRRect(govde, kenar);
      final katlar = a.model == 4 ? 2 : 1;
      final katYuk = (alt - ust - h * 0.16) / katlar;
      for (var k = 0; k < katlar; k++) {
        final y0 = ust + h * 0.07 + k * katYuk;
        final y1 = y0 + katYuk * 0.62;
        final pencere = a.model == 2 ? 6 : 5;
        for (var i = 0; i < pencere; i++) {
          final x0 = w * 0.08 + i * (w * 0.74 / pencere);
          c.drawRRect(RRect.fromLTRBR(x0, y0, x0 + w * 0.74 / pencere - w * 0.025, y1, const Radius.circular(2)), cam);
        }
        // Ön cam
        c.drawRRect(RRect.fromLTRBR(w * 0.84, y0, w * 0.95, y1 + (k == katlar - 1 ? katYuk * 0.2 : 0), const Radius.circular(3)), cam);
      }
      // Kapı
      c.drawRect(Rect.fromLTRB(w * 0.62, ust + h * 0.07 + (katlar - 1) * katYuk, w * 0.71, alt - h * 0.1),
          Paint()..color = const Color(0xFF2B4B60).withValues(alpha: 0.65));
      if (a.model == 1) {
        // Körük
        final kx = w * 0.46;
        for (var i = 0; i < 4; i++) {
          c.drawLine(Offset(kx + i * w * 0.012, ust + h * 0.02), Offset(kx + i * w * 0.012, alt - h * 0.02),
              Paint()
                ..color = const Color(0xFF333333)
                ..strokeWidth = max(1.0, w * 0.008));
        }
      }
      if (a.model == 2) {
        // Pantograf
        final p = Paint()
          ..color = const Color(0xFF333333)
          ..strokeWidth = max(1.0, w * 0.015)
          ..style = PaintingStyle.stroke;
        c.drawLine(Offset(w * 0.48, ust), Offset(w * 0.58, ust - h * 0.2), p);
        c.drawLine(Offset(w * 0.68, ust), Offset(w * 0.58, ust - h * 0.2), p);
        c.drawLine(Offset(w * 0.46, ust - h * 0.21), Offset(w * 0.70, ust - h * 0.21), p);
      }
    }

    // Ön tabela
    final tabela = a.tabela.trim();
    if (tabela.isNotEmpty) {
      final r = Rect.fromLTWH(govde.left + w * 0.04, max(0.0, govde.top - h * 0.19), w * (a.model == 2 ? 0.32 : 0.5), h * 0.17);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), Paint()..color = const Color(0xFF111111));
      final tp = TextPainter(
        text: TextSpan(
          text: tabela,
          style: TextStyle(color: const Color(0xFFFFB300), fontSize: h * 0.16, fontWeight: FontWeight.w900, height: 1),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r.width - 4);
      tp.paint(c, Offset(r.center.dx - tp.width / 2, r.center.dy - tp.height / 2));
    }

    // Farlar
    c.drawCircle(Offset(w * 0.95, alt - h * 0.14), max(1.2, h * 0.04), Paint()..color = const Color(0xFFFFF59D));

    // Tekerlekler
    final tekerler = a.model == 1 ? [0.18, 0.5, 0.82] : (a.model == 3 ? [0.22, 0.78] : [0.2, 0.8]);
    for (final x in tekerler) {
      c.drawCircle(Offset(w * x, tekerY), tekerR, teker);
      c.drawCircle(Offset(w * x, tekerY), tekerR * 0.45, jant);
    }
  }

  @override
  bool shouldRepaint(covariant _OtobusRessami eski) =>
      eski.a.renk != a.renk || eski.a.model != a.model || eski.a.tabela != a.tabela;
}
