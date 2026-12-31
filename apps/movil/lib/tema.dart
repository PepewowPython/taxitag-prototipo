import 'package:material_ui/material_ui.dart';

/// Colores fijos de docs/identidad-visual.md. Los demás salen del esquema del tema.
abstract final class Colores {
  static const marca = Color(0xFFFFC20E);
  static const noche = Color(0xFF1B1F1D);
}

/// El amarillo es la marca y nunca una alerta: lo pendiente va en azul (tertiary) y lo que falla en rojo (error).
ThemeData temaTaxitag(Brightness b) {
  final claro = b == Brightness.light;
  Color c(int enClaro, int enOscuro) => Color(claro ? enClaro : enOscuro);
  final tinta = c(0xFF1B1F1D, 0xFFF1F3F1), apoyo = c(0xFF56605B, 0xFFAAB4AE);
  final esquema = (claro ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
    primary: tinta,
    onPrimary: c(0xFFFFFFFF, 0xFF1B1F1D),
    secondaryContainer: Colores.marca,
    onSecondaryContainer: Colores.noche,
    tertiaryContainer: c(0xFFE3EBFF, 0xFF1D2C55),
    onTertiaryContainer: c(0xFF1B3F9E, 0xFFB9CCFF),
    surface: c(0xFFFFFFFF, 0xFF161917),
    onSurface: tinta,
    onSurfaceVariant: apoyo,
    surfaceContainer: c(0xFFF4F5F2, 0xFF1F2421),
    surfaceContainerLow: c(0xFFF4F5F2, 0xFF1F2421),
    surfaceContainerHigh: c(0xFFFFFFFF, 0xFF1F2421),
    surfaceContainerHighest: c(0xFFE3E6E3, 0xFF2D332F),
    outline: c(0xFF7A837D, 0xFF8A948E),
    outlineVariant: c(0xFFD7DBD8, 0xFF363D39),
    error: c(0xFF9A3412, 0xFFFFB4A2),
    errorContainer: c(0xFFFDE2DD, 0xFF46211A),
    onErrorContainer: c(0xFF9A3412, 0xFFFFB4A2),
  );
  const titulo = TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w700);
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const boton = TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: esquema,
    scaffoldBackgroundColor: esquema.surface,
    fontFamily: 'Inter',
    textTheme: TextTheme(
      headlineMedium: titulo.copyWith(fontSize: 26),
      headlineSmall: titulo.copyWith(fontSize: 26),
      titleLarge: titulo.copyWith(fontSize: 20),
      titleMedium: titulo.copyWith(fontSize: 18),
      bodyLarge: const TextStyle(fontSize: 16, letterSpacing: 0),
      bodyMedium: const TextStyle(fontSize: 14, height: 1.4, letterSpacing: 0),
    ).apply(bodyColor: tinta, displayColor: tinta),
    appBarTheme: AppBarThemeData(backgroundColor: esquema.surface, scrolledUnderElevation: 0, titleTextStyle: titulo.copyWith(fontSize: 22, color: tinta)),
    inputDecorationTheme: InputDecorationThemeData(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56), shape: forma, textStyle: boton, backgroundColor: Colores.marca, foregroundColor: Colores.noche),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: forma, textStyle: boton, foregroundColor: tinta, side: BorderSide(color: esquema.outline)),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: forma),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: boton, minimumSize: const Size(48, 48))),
    cardTheme: CardThemeData(elevation: 0, color: esquema.surfaceContainer, shape: forma),
  );
}

/// Símbolo y nombre. Las medidas son las de diseno/logo/simbolo.svg, sobre un cuadro de 96.
class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) {
    final cuerpo = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: 'Taxitag',
      excludeSemantics: true,
      child: FittedBox(
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
          CustomPaint(size: const Size.square(56), painter: Simbolo(cuerpo)),
          Text('Taxitag', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 40, fontWeight: FontWeight.w700, color: cuerpo)),
        ]),
      ),
    );
  }
}

class Simbolo extends CustomPainter {
  const Simbolo(this.cuerpo);
  final Color cuerpo;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    const r = Radius.circular(5);
    final p = Paint()..color = cuerpo;
    canvas.drawRRect(RRect.fromLTRBR(32, 8, 92, 36, r), p);
    for (final (x, y) in const [(30.0, 40.0), (54.0, 40.0), (42.0, 52.0)]) {
      canvas.drawRect(Rect.fromLTWH(x, y, 12, 12), p);
    }
    canvas.drawRRect(RRect.fromLTRBAndCorners(30, 64, 66, 88, bottomLeft: r, bottomRight: r), p);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(RRect.fromLTRBR(4, 8, 28, 36, r))
        ..addOval(Rect.fromCircle(center: const Offset(16, 22), radius: 5)),
      Paint()..color = Colores.marca,
    );
  }

  @override
  bool shouldRepaint(Simbolo old) => old.cuerpo != cuerpo;
}
