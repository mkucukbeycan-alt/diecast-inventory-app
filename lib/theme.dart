// "Pit Lane" look, picked by Mehmet on 2 Dec 2026: dark racing theme with a
// red accent, checkered-flag strip, bold italic condensed numbers and
// colour-coded categories.
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class PL {
  static const bg = Color(0xFF101217);
  static const surface = Color(0xFF1A1D24);
  static const surface2 = Color(0xFF16181E);
  static const border = Color(0xFF2B2F38);
  static const text = Color(0xFFF4F5F7);
  static const muted = Color(0xFFA9AEB8);
  static const red = Color(0xFFE10600);
  static const redDark = Color(0xFFB00500);
  static const yellow = Color(0xFFFFC400);
  static const blue = Color(0xFF4DA3FF);
  static const green = Color(0xFF3DDC97);
  static const purple = Color(0xFFC77DFF);
  static const orange = Color(0xFFFF8A3D);

  /// One colour per category, in category order; repeats after six.
  static const catColors = [blue, purple, yellow, red, green, orange];
  static Color forCat(int pos) =>
      catColors[(pos < 0 ? 0 : pos) % catColors.length];

  /// Bars for other breakdowns cycle through the same palette.
  static Color series(int i) =>
      [red, yellow, blue, green, purple, orange][i % 6];

  /// Bold italic condensed display type for numbers and headings.
  static TextStyle display(
    double size, {
    Color color = text,
    FontWeight weight = FontWeight.w800,
  }) => GoogleFonts.barlowCondensed(
    fontSize: size,
    fontStyle: FontStyle.italic,
    fontWeight: weight,
    color: color,
    height: 1,
  );

  static TextStyle heading([double size = 20]) => GoogleFonts.barlowCondensed(
    fontSize: size,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w600,
    color: text,
    letterSpacing: .5,
  );

  static ThemeData theme() {
    final base = ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: red,
        onPrimary: Colors.white,
        primaryContainer: redDark,
        onPrimaryContainer: Colors.white,
        secondary: yellow,
        onSecondary: bg,
        tertiary: blue,
        surface: bg,
        onSurface: text,
        surfaceContainerHighest: border,
        surfaceContainerHigh: surface,
        surfaceContainer: surface,
        surfaceContainerLow: surface2,
        onSurfaceVariant: muted,
        outline: muted,
        outlineVariant: border,
        error: Color(0xFFFF6B6B),
      ),
      scaffoldBackgroundColor: bg,
    );
    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme)
          .apply(bodyColor: text, displayColor: text),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: border),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        titleTextStyle: heading(22),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: red,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: text),
        secondaryLabelStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        checkmarkColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: red),
        ),
        hintStyle: const TextStyle(color: muted),
      ),
      dividerTheme: const DividerThemeData(color: border, space: 1),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: surface2),
      dialogTheme: const DialogThemeData(backgroundColor: surface),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: red,
        linearTrackColor: border,
      ),
    );
  }
}

/// Two-row checkered flag strip.
class CheckeredStrip extends StatelessWidget {
  final double cell;
  const CheckeredStrip({super.key, this.cell = 10});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: cell * 2,
    width: double.infinity,
    child: CustomPaint(painter: _CheckerPainter(cell)),
  );
}

class _CheckerPainter extends CustomPainter {
  final double cell;
  _CheckerPainter(this.cell);
  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = PL.text.withValues(alpha: .9);
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i * cell < size.width; i++) {
        if ((i + row).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(i * cell, row * cell, cell, cell),
            light,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => old.cell != cell;
}

/// Line-art GT car with speed lines, used as decoration.
class CarArt extends StatelessWidget {
  final double width;
  final Color color;
  final Color wheelFill;
  const CarArt({
    super.key,
    this.width = 230,
    this.color = PL.yellow,
    this.wheelFill = PL.bg,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width * 98 / 300,
    child: CustomPaint(painter: _CarPainter(color, wheelFill)),
  );
}

class _CarPainter extends CustomPainter {
  final Color color, wheelFill;
  _CarPainter(this.color, this.wheelFill);
  @override
  void paint(Canvas canvas, Size size) {
    // Side view of a 911 GT3 RS (992), nose to the right: low sloping
    // bonnet, fastback roof, ducktail and the tall swan-neck wing.
    canvas.scale(size.width / 300, size.height / 98);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const wy = 80.0, wr = 16.0, rearX = 92.0, frontX = 218.0;
    final body = Path()
      ..moveTo(40, wy - 4)
      // tail and ducktail
      ..lineTo(36, 54)
      ..cubicTo(36, 48, 40, 45, 48, 44)
      // fastback rising to the roof
      ..cubicTo(64, 38, 88, 22, 120, 16)
      ..cubicTo(134, 13, 148, 13, 156, 16)
      // windscreen down to the cowl
      ..lineTo(188, 33)
      // short bonnet down to the nose
      ..cubicTo(214, 36, 240, 41, 256, 47)
      ..cubicTo(266, 51, 270, 60, 268, 70)
      ..lineTo(264, wy - 2)
      // front arch
      ..lineTo(frontX + wr + 4, wy - 2)
      ..arcToPoint(
        Offset(frontX - wr - 4, wy - 2),
        radius: const Radius.circular(wr + 4),
        clockwise: false,
      )
      // sill
      ..lineTo(rearX + wr + 4, wy - 2)
      // rear arch
      ..arcToPoint(
        Offset(rearX - wr - 4, wy - 2),
        radius: const Radius.circular(wr + 4),
        clockwise: false,
      )
      ..close();
    final glass = Path()
      ..moveTo(82, 37)
      ..cubicTo(96, 28, 110, 21, 124, 19)
      ..cubicTo(136, 17, 146, 17, 152, 19)
      ..lineTo(176, 35)
      ..close();
    canvas.drawPath(body, stroke);
    canvas.drawPath(glass, stroke);
    final thin = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    // B-pillar, door line and the side intake ahead of the rear wheel
    canvas.drawLine(const Offset(140, 18), const Offset(134, 36), stroke);
    canvas.drawLine(const Offset(178, 38), const Offset(176, 62), thin);
    canvas.drawLine(const Offset(124, 44), const Offset(118, 54), thin);
    canvas.drawLine(const Offset(130, 44), const Offset(124, 54), thin);
    // swan-neck wing above the ducktail
    final wing = Path()
      ..moveTo(24, 10)
      ..cubicTo(40, 5, 62, 4, 80, 6)
      ..lineTo(79, 11)
      ..cubicTo(62, 10, 42, 11, 26, 15)
      ..close();
    canvas.drawPath(wing, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(60, 40)
        ..cubicTo(58, 26, 60, 12, 66, 4)
        ..lineTo(70, 5),
      stroke,
    );
    // front wing louvres and headlamp
    for (var k = 0; k < 3; k++) {
      final x = 200.0 + k * 7;
      canvas.drawLine(
        Offset(x, 37.5 + k * .8),
        Offset(x + 4, 38 + k * .8),
        thin,
      );
    }
    canvas.save();
    canvas.translate(244, 44);
    canvas.rotate(.35);
    canvas.drawOval(const Rect.fromLTWH(-6, -4, 12, 8), thin);
    canvas.restore();
    // wheels with centre-lock hubs
    final fill = Paint()..color = wheelFill;
    for (final x in [rearX, frontX]) {
      canvas.drawCircle(Offset(x, wy), wr, fill);
      canvas.drawCircle(Offset(x, wy), wr, stroke);
      canvas.drawCircle(Offset(x, wy), 4.5, thin);
    }
    final speed = Paint()
      ..color = PL.text.withValues(alpha: .6)
      ..strokeWidth = 2;
    canvas.drawLine(const Offset(-40, 34), const Offset(20, 34), speed);
    canvas.drawLine(const Offset(-24, 54), const Offset(28, 54), speed);
  }

  @override
  bool shouldRepaint(_CarPainter old) => old.color != color;
}

/// The red hero band with a diagonal cut, as in the mockup.
class HeroBand extends StatelessWidget {
  final Widget child;
  final double height;
  const HeroBand({super.key, required this.child, this.height = 150});
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment(-1, -.6),
        end: Alignment(1, .6),
        colors: [
          PL.red,
          PL.red,
          PL.redDark,
          PL.redDark,
          PL.surface,
          PL.surface,
        ],
        stops: [0, .58, .58, .62, .62, 1],
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}
