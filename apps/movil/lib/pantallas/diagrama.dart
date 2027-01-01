import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../dominio/partes.dart';
import '../tema.dart';

/// Color, ícono y texto de cada revisión: nunca solo el color. El amarillo es la marca, así que lo próximo va en azul.
({String texto, IconData icono, Color color, Color fondo}) aspecto(Revision r, ColorScheme c) {
  final claro = c.brightness == Brightness.light;
  return switch (r) {
    Revision.sinAnotar => (texto: 'Sin anotar', icono: Icons.remove_circle_outline, color: c.outline, fondo: c.surfaceContainerHighest),
    Revision.alDia => (texto: 'Al día', icono: Icons.check_circle, color: const Color(0xFF2F7D43), fondo: Color(claro ? 0xFFE6F4EA : 0xFF1B3523)),
    Revision.pronto => (texto: 'Toca pronto', icono: Icons.schedule, color: const Color(0xFF2F5BD3), fondo: c.tertiaryContainer),
    Revision.vencido => (texto: 'Vencido o con falla', icono: Icons.error, color: const Color(0xFFC2410C), fondo: c.errorContainer),
  };
}

/// Una pieza del dibujo, en el cuadro de 200 × 388 del taxi visto desde arriba, con el frente hacia arriba.
typedef _Pieza = ({Parte parte, Zona zona, Rect forma, String tipo});

const _piezas = <_Pieza>[
  (parte: Parte.motor, zona: Zona.adelante, forma: Rect.fromLTRB(72, 34, 128, 98), tipo: 'caja'),
  (parte: Parte.electrico, zona: Zona.adelante, forma: Rect.fromLTRB(38, 36, 62, 60), tipo: 'caja'),
  (parte: Parte.electrico, zona: Zona.adelante, forma: Rect.fromLTRB(36, 12, 64, 22), tipo: 'luz'),
  (parte: Parte.electrico, zona: Zona.adelante, forma: Rect.fromLTRB(136, 12, 164, 22), tipo: 'luz'),
  (parte: Parte.llantas, zona: Zona.adelante, forma: Rect.fromLTRB(12, 62, 32, 112), tipo: 'llanta'),
  (parte: Parte.llantas, zona: Zona.adelante, forma: Rect.fromLTRB(168, 62, 188, 112), tipo: 'llanta'),
  (parte: Parte.frenos, zona: Zona.adelante, forma: Rect.fromLTRB(36, 76, 56, 96), tipo: 'disco'),
  (parte: Parte.frenos, zona: Zona.adelante, forma: Rect.fromLTRB(144, 76, 164, 96), tipo: 'disco'),
  (parte: Parte.cabina, zona: Zona.cabina, forma: Rect.fromLTRB(42, 152, 158, 252), tipo: 'techo'),
  (parte: Parte.llantas, zona: Zona.atras, forma: Rect.fromLTRB(12, 280, 32, 330), tipo: 'llanta'),
  (parte: Parte.llantas, zona: Zona.atras, forma: Rect.fromLTRB(168, 280, 188, 330), tipo: 'llanta'),
  (parte: Parte.frenos, zona: Zona.atras, forma: Rect.fromLTRB(36, 295, 56, 315), tipo: 'disco'),
  (parte: Parte.frenos, zona: Zona.atras, forma: Rect.fromLTRB(144, 295, 164, 315), tipo: 'disco'),
  (parte: Parte.electrico, zona: Zona.atras, forma: Rect.fromLTRB(36, 364, 64, 374), tipo: 'luz'),
  (parte: Parte.electrico, zona: Zona.atras, forma: Rect.fromLTRB(136, 364, 164, 374), tipo: 'luz'),
];

/// Lo que ocupa cada franja en el cuadro del dibujo.
const _franjas = {Zona.adelante: Rect.fromLTRB(0, 0, 200, 134), Zona.cabina: Rect.fromLTRB(0, 134, 200, 262), Zona.atras: Rect.fromLTRB(0, 262, 200, 388)};
const _ventana = Rect.fromLTRB(0, 0, 200, 388);

/// El taxi visto desde arriba. Se toca por franjas, como los ejes de las mulas en Tractotag, y cada parte lleva el color de su revisión.
class DiagramaTaxi extends StatelessWidget {
  const DiagramaTaxi({required this.revisados, required this.alTocar, this.zona, super.key});
  final List<Revisado> revisados;
  final Zona? zona;
  final ValueChanged<Zona> alTocar;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, caja) {
        // A los lados quedan los nombres y los íconos. En una pantalla angosta el carro se encoge, pero nunca queda al revés.
        final escala = min(max(caja.maxWidth - 200, caja.maxWidth * .4) / _ventana.width, caja.maxHeight / _ventana.height);
        final origen = Offset((caja.maxWidth - _ventana.width * escala) / 2, (caja.maxHeight - _ventana.height * escala) / 2);
        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _Pintor(revisados: revisados, zona: zona, escala: escala, origen: origen, c: c),
                ),
              ),
            ),
            for (final MapEntry(key: z, value: f) in _franjas.entries)
              if (revisionDe(revisados, z) case final r)
                Positioned(
                  left: 0,
                  right: 0,
                  top: origen.dy + f.top * escala,
                  height: f.height * escala,
                  child: Semantics(
                    button: true,
                    selected: zona == z,
                    label: '${z.nombre}, ${aspecto(r, c).texto}',
                    excludeSemantics: true,
                    onTap: () => alTocar(z),
                    child: GestureDetector(
                      key: Key('zona-${z.name}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => alTocar(z),
                      child: Row(
                        children: [
                          SizedBox(
                            width: min(96, max(0, caja.maxWidth - 46)),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 16),
                              child: Text(
                                z.nombre,
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontFamily: 'SpaceGrotesk',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: zona == z ? c.onSurface : c.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          // Lo peor de la franja, para verlo sin buscar en el dibujo.
                          Padding(
                            padding: const EdgeInsets.only(right: 24),
                            child: Icon(aspecto(r, c).icono, size: 22, color: aspecto(r, c).color),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor({required this.revisados, required this.zona, required this.escala, required this.origen, required this.c});
  final List<Revisado> revisados;
  final Zona? zona;
  final double escala;
  final Offset origen;
  final ColorScheme c;

  bool get _claro => c.brightness == Brightness.light;

  @override
  void paint(Canvas canvas, Size size) {
    if (zona case final z?) {
      final f = _franjas[z]!;
      canvas.drawRect(Rect.fromLTWH(0, origen.dy + f.top * escala, size.width, f.height * escala), Paint()..color = Colores.marca.withValues(alpha: .18));
    }
    canvas
      ..save()
      ..translate(origen.dx, origen.dy)
      ..scale(escala);
    _carroceria(canvas);
    // Ejes de rueda a rueda, con el color de la suspensión. El motor y los discos quedan encima.
    for (final (y, z) in const [(83.0, Zona.adelante), (302.0, Zona.atras)]) {
      final r = revisionDe(revisados, z, Parte.suspension);
      canvas.drawRect(Rect.fromLTRB(30, y, 170, y + 6), Paint()..color = r == Revision.sinAnotar ? c.outlineVariant : aspecto(r, c).color);
    }
    for (final p in _piezas) {
      _dibujar(canvas, p, revisionDe(revisados, p.zona, p.parte));
    }
    _aviso(canvas);
    canvas.restore();
  }

  void _carroceria(Canvas canvas) {
    final cuerpo = RRect.fromLTRBAndCorners(
      24,
      4,
      176,
      384,
      topLeft: const Radius.circular(44),
      topRight: const Radius.circular(44),
      bottomLeft: const Radius.circular(30),
      bottomRight: const Radius.circular(30),
    );
    final contorno = Paint()
      ..color = c.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final vidrio = Paint()..color = _claro ? const Color(0xFFB9C3CC) : const Color(0xFF3A4550);
    canvas
      ..drawRRect(cuerpo, Paint()..color = c.surfaceContainer)
      ..drawRRect(cuerpo, contorno);
    final parabrisas = Path()
      ..moveTo(40, 150)
      ..quadraticBezierTo(100, 116, 160, 150)
      ..lineTo(152, 132)
      ..quadraticBezierTo(100, 108, 48, 132)
      ..close();
    final trasero = Path()
      ..moveTo(42, 256)
      ..quadraticBezierTo(100, 280, 158, 256)
      ..lineTo(150, 272)
      ..quadraticBezierTo(100, 292, 50, 272)
      ..close();
    canvas
      ..drawPath(parabrisas, vidrio)
      ..drawPath(trasero, vidrio);
    // El capó y el baúl, solo como líneas.
    final linea = Paint()
      ..color = c.outlineVariant
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas
      ..drawLine(const Offset(66, 26), const Offset(66, 110), linea)
      ..drawLine(const Offset(134, 26), const Offset(134, 110), linea)
      ..drawLine(const Offset(40, 344), const Offset(160, 344), linea);
  }

  void _dibujar(Canvas canvas, _Pieza p, Revision r) {
    final a = aspecto(r, c);
    final pendiente = r == Revision.pronto || r == Revision.vencido;
    switch (p.tipo) {
      case 'llanta':
        final forma = RRect.fromRectAndRadius(p.forma, const Radius.circular(6));
        canvas.drawRRect(forma, Paint()..color = pendiente ? a.color : (_claro ? Colores.noche : const Color(0xFF5A645E)));
        final labrado = Paint()
          ..color = switch (r) {
            Revision.alDia => const Color(0xFF4CAF68),
            Revision.sinAnotar => const Color(0xFF8A948E),
            _ => Colors.white.withValues(alpha: .4),
          }
          ..strokeWidth = 2;
        for (final dy in const [12.0, 22.0, 32.0, 42.0]) {
          canvas.drawLine(Offset(p.forma.left + 4, p.forma.top + dy), Offset(p.forma.right - 4, p.forma.top + dy), labrado);
        }
      case 'disco':
        _lleno(canvas, Path()..addOval(p.forma), r);
        canvas.drawCircle(p.forma.center, 3, Paint()..color = c.surface);
      case 'techo':
        _lleno(canvas, Path()..addRRect(RRect.fromRectAndRadius(p.forma, const Radius.circular(14))), r);
        // El aviso de taxi en el techo es de la marca, nunca de un estado.
        final aviso = RRect.fromRectAndRadius(Rect.fromCenter(center: p.forma.center.translate(0, -26), width: 52, height: 18), const Radius.circular(4));
        canvas.drawRRect(aviso, Paint()..color = Colores.marca);
        final texto = TextPainter(
          text: const TextSpan(
            text: 'TAXI',
            style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 11, fontWeight: FontWeight.w700, color: Colores.noche, letterSpacing: 1.5),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        texto.paint(canvas, aviso.center - Offset(texto.width / 2, texto.height / 2));
      default:
        _lleno(canvas, Path()..addRRect(RRect.fromRectAndRadius(p.forma, Radius.circular(p.tipo == 'luz' ? 5 : 6))), r);
    }
    if (pendiente && p.tipo != 'disco' && p.tipo != 'luz') _marca(canvas, p.tipo == 'techo' ? p.forma.center.translate(0, 18) : p.forma.center, r);
  }

  /// Al día va apenas teñido con su borde; lo pendiente, lleno de su color; sin anotar, del color del carro con borde gris.
  void _lleno(Canvas canvas, Path forma, Revision r) {
    final a = aspecto(r, c);
    final pendiente = r == Revision.pronto || r == Revision.vencido;
    canvas.drawPath(
      forma,
      Paint()
        ..color = pendiente
            ? a.color
            : r == Revision.alDia
            ? a.fondo
            : c.surfaceContainerHighest,
    );
    canvas.drawPath(
      forma,
      Paint()
        ..color = r == Revision.sinAnotar ? c.outline : a.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  /// Círculo si toca pronto, admiración si está vencido: se distinguen sin ver el color.
  void _marca(Canvas canvas, Offset centro, Revision r) {
    final blanco = Paint()..color = Colors.white;
    if (r == Revision.pronto) {
      canvas.drawCircle(centro, 5, blanco);
    } else {
      canvas
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: centro.translate(0, -3), width: 4.5, height: 11), const Radius.circular(2)), blanco)
        ..drawCircle(centro.translate(0, 7), 2.5, blanco);
    }
  }

  /// Las luces y los discos son pequeños para una marca: un punto blanco encima basta si están pendientes.
  void _aviso(Canvas canvas) {
    for (final p in _piezas.where((p) => p.tipo == 'disco' || p.tipo == 'luz')) {
      final r = revisionDe(revisados, p.zona, p.parte);
      if (r == Revision.pronto || r == Revision.vencido) canvas.drawCircle(p.forma.center, 2.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Pintor o) => o.zona != zona || o.escala != escala || o.origen != origen || o.c != c || !_iguales(o.revisados);

  bool _iguales(List<Revisado> o) =>
      o.length == revisados.length &&
      [for (var i = 0; i < o.length; i++) o[i].revision == revisados[i].revision && o[i].parte == revisados[i].parte].every((x) => x);
}
