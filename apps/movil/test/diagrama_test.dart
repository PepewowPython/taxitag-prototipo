// El dibujo del taxi: dónde cae cada mantenimiento o falla, y tocarlo por franjas.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taxitag/dominio/estado.dart';
import 'package:taxitag/dominio/partes.dart';
import 'package:taxitag/pantallas/diagrama.dart';

void main() {
  test('cada cosa cae en su parte y su franja', () {
    String donde(String t) => '${ubicar(t).parte.name} ${(ubicar(t).zonas.map((z) => z.name).toList()..sort()).join(',')}';
    expect(donde('Cambio de aceite y filtro'), 'motor adelante');
    expect(donde('Filtro de aire'), 'motor adelante');
    expect(donde('Bujías'), 'motor adelante');
    expect(donde('Se recalienta subiendo'), 'motor adelante');
    expect(donde('Líquido de frenos'), 'frenos adelante,atras');
    expect(donde('Pastillas de freno delanteras'), 'frenos adelante');
    expect(donde('Rotación y alineación de llantas'), 'llantas adelante,atras');
    expect(donde('Llanta trasera pinchada'), 'llantas atras');
    expect(donde('Batería'), 'electrico adelante');
    expect(donde('No prende el stop'), 'electrico atras');
    expect(donde('Direccional dañada'), 'electrico adelante,atras');
    expect(donde('Amortiguadores'), 'suspension adelante,atras');
    expect(donde('Aire acondicionado'), 'cabina cabina');
    expect(donde('Taxímetro'), 'cabina cabina');
  });

  test('la franja toma lo peor de lo suyo, y una falla cuenta como vencida', () {
    Revisado r(String t, Revision v) => (parte: ubicar(t).parte, zonas: ubicar(t).zonas, revision: v, fila: <String, Object?>{}, falla: false);
    final lista = [r('Aceite', Revision.alDia), r('Batería', Revision.pronto), r('Llantas', Revision.alDia)];
    expect(revisionDe(lista, Zona.adelante), Revision.pronto);
    expect(revisionDe(lista, Zona.adelante, Parte.motor), Revision.alDia);
    expect(revisionDe(lista, Zona.atras), Revision.alDia);
    expect(revisionDe(lista, Zona.cabina), Revision.sinAnotar);
  });

  test('del estado: la falla abierta va en rojo y el conductor no ve los mantenimientos', () {
    final servidor = {
      'vehiculos': {'v': <String, Object?>{'id': 'v', 'placa': 'ZZA001', 'km_actual': 80000}},
      'mantenimientos': {'m': <String, Object?>{'id': 'm', 'vehiculo_id': 'v', 'nombre': 'Revisión de frenos', 'cada_km': 10000, 'ultimo_km': 79800, 'ultima_fecha': '2026-12-01'}},
      'novedades': {'f': <String, Object?>{'id': 'f', 'vehiculo_id': 'v', 'descripcion': 'Suena el motor', 'parado': false, 'desde': '2026-12-30T12:00:00Z', 'hasta': null}},
    };
    final duena = revisados(Estado(servidor, [], yo: 'd', rol: 'dueno'), 'v');
    expect(revisionDe(duena, Zona.adelante, Parte.motor), Revision.vencido);
    expect(revisionDe(duena, Zona.atras, Parte.frenos), Revision.alDia);
    final conductor = revisados(Estado(servidor, [], yo: 'c', rol: 'conductor'), 'v');
    expect(conductor.map((x) => x.falla), [true]);
  });

  testWidgets('se toca por franjas y cada una dice cómo está', (t) async {
    Zona? tocada;
    final lista = <Revisado>[(parte: Parte.motor, zonas: {Zona.adelante}, revision: Revision.vencido, fila: {}, falla: true)];
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(height: 300, child: DiagramaTaxi(revisados: lista, alTocar: (z) => tocada = z)))));
    expect(find.bySemanticsLabel('Adelante, Vencido o con falla'), findsOneWidget);
    expect(find.bySemanticsLabel('Cabina, Sin anotar'), findsOneWidget);
    await t.tap(find.byKey(const Key('zona-atras')));
    expect(tocada, Zona.atras);
    expect(t.takeException(), isNull);
  });
}
