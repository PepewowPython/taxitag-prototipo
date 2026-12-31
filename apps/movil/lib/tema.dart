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

/// Símbolo y nombre. El símbolo es una etiqueta con su ojal y un taxi de lado, sobre un cuadro de 96: el mismo del ícono de la app.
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
          CustomPaint(size: const Size.square(56), painter: const Simbolo()),
          Text('Taxitag', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 40, fontWeight: FontWeight.w700, color: cuerpo)),
        ]),
      ),
    );
  }
}

/// Las formas del símbolo. Las mismas están en android/app/src/main/res/drawable/ic_frente.xml.
abstract final class FormasSimbolo {
  static Path etiqueta() => Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(32, 14)
    ..lineTo(84, 14)
    ..quadraticBezierTo(90, 14, 90, 20)
    ..lineTo(90, 76)
    ..quadraticBezierTo(90, 82, 84, 82)
    ..lineTo(32, 82)
    ..quadraticBezierTo(29, 82, 27.2, 79.6)
    ..lineTo(9.6, 51)
    ..quadraticBezierTo(8, 48, 9.6, 45)
    ..lineTo(27.2, 16.4)
    ..quadraticBezierTo(29, 14, 32, 14)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(22, 48), radius: 5));

  /// El taxi entero, con el aviso del techo y los guardabarros. Se dibuja corrido para quedar centrado en la etiqueta.
  static Path taxi() => Path()
    ..moveTo(47, 37)
    ..lineTo(73, 37)
    ..lineTo(80, 48)
    ..lineTo(83, 48)
    ..quadraticBezierTo(87, 48, 87, 52)
    ..lineTo(87, 60)
    ..quadraticBezierTo(87, 63, 84, 63)
    ..lineTo(82.5, 63)
    ..arcToPoint(const Offset(65.5, 63), radius: const Radius.circular(8.5))
    ..lineTo(55.5, 63)
    ..arcToPoint(const Offset(38.5, 63), radius: const Radius.circular(8.5))
    ..lineTo(38, 63)
    ..quadraticBezierTo(35, 63, 35, 60)
    ..lineTo(35, 52)
    ..quadraticBezierTo(35, 48, 39, 48)
    ..lineTo(41, 48)
    ..close()
    ..addRect(const Rect.fromLTWH(56, 31, 10, 5));

  static Path ventanas() => Path()
    ..addPolygon(const [Offset(48.6, 46), Offset(52, 40), Offset(58, 40), Offset(58, 46)], true)
    ..addPolygon(const [Offset(62, 46), Offset(62, 40), Offset(69.6, 40), Offset(73.6, 46)], true);

  static const ruedas = [Offset(47, 63), Offset(74, 63)];
  static const corrido = Offset(-2.5, -3);
}

class Simbolo extends CustomPainter {
  const Simbolo();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final marca = Paint()..color = Colores.marca, noche = Paint()..color = Colores.noche;
    canvas
      ..drawPath(FormasSimbolo.etiqueta(), marca)
      ..translate(FormasSimbolo.corrido.dx, FormasSimbolo.corrido.dy)
      ..drawPath(FormasSimbolo.taxi(), noche)
      ..drawPath(FormasSimbolo.ventanas(), marca);
    for (final r in FormasSimbolo.ruedas) {
      canvas
        ..drawCircle(r, 8.5, marca)
        ..drawCircle(r, 6.5, noche)
        ..drawCircle(r, 2.5, marca);
    }
  }

  @override
  bool shouldRepaint(Simbolo old) => false;
}
