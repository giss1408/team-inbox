import 'package:material_ui/material_ui.dart';

/// The launcher icon, drawn: a checked message dropping into an inbox tray.
/// The shapes are those of android/app/src/main/res/drawable/ic_launcher_foreground.xml.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key = const Key('logo'), this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          label: 'Team inbox logo',
          child: CustomPaint(size: Size.square(size), painter: const _LogoPainter()),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // the icon's visible part is the middle 72 units of its 108
    canvas.scale(size.width / 72);
    canvas.translate(-18, -18);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(18, 18, 72, 72), const Radius.circular(16)), Paint()..color = const Color(0xFF0B6B5D));
    const corner = Radius.circular(7);
    final message = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(43, 28)
      ..lineTo(65, 28)
      ..arcToPoint(const Offset(72, 35), radius: corner)
      ..lineTo(72, 45)
      ..arcToPoint(const Offset(65, 52), radius: corner)
      ..lineTo(52, 52)
      ..lineTo(44, 60)
      ..lineTo(44, 52)
      ..lineTo(43, 52)
      ..arcToPoint(const Offset(36, 45), radius: corner)
      ..lineTo(36, 35)
      ..arcToPoint(const Offset(43, 28), radius: corner)
      ..close()
      ..addPolygon(const [Offset(43, 40), Offset(46.5, 36.5), Offset(51, 41), Offset(61.5, 30.5), Offset(65, 34), Offset(51, 48)], true);
    const end = Radius.circular(6);
    final tray = Path()
      ..moveTo(28, 60)
      ..lineTo(40, 60)
      ..lineTo(45, 68)
      ..lineTo(63, 68)
      ..lineTo(68, 60)
      ..lineTo(80, 60)
      ..lineTo(80, 73)
      ..arcToPoint(const Offset(74, 79), radius: end)
      ..lineTo(34, 79)
      ..arcToPoint(const Offset(28, 73), radius: end)
      ..close();
    final white = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawPath(message, white);
    canvas.drawPath(tray, white);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => false;
}
