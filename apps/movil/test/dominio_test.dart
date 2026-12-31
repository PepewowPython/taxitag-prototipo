import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxitag/datos/base.dart';
import 'package:taxitag/dominio/estado.dart';
import 'package:taxitag/dominio/formato.dart';

void main() {
  group('saldo, los mismos casos de la base', () {
    final casos = (jsonDecode(File('../../contratos/casos-saldo.json').readAsStringSync()) as Map)['casos'] as List;
    for (final k in casos.cast<Map<String, Object?>>()) {
      test(k['nombre']!, () {
        var n = 0;
        Map<String, Fila> filas(String lista, Fila Function(Fila) f) => {
              for (final x in (k[lista] as List).cast<Fila>())
                '${++n}': {'id': '$n', 'conductor_id': 'c', 'vehiculo_id': 'v', 'anulado_por': x['anulado'] == true ? 'd' : null, ...f(x)},
            };
        final e = Estado({
          'turnos': filas('turnos', (t) => {'fecha_jornada': t['fecha'], 'cuota_cop': t['cuota'], 'estado': t['estado'], 'por_revisar': t['por_revisar'] ?? false}),
          'dias_especiales': filas('dias', (d) => {'fecha': d['fecha'], 'cuota_cop': d['cuota']}),
          'movimientos': filas('movimientos', (m) => {'tipo': m['tipo'], 'valor_cop': m['valor'], 'estado': m['estado'], 'hecho_en': '2026-12-01T12:00:00Z', 'concepto': 'x'}),
          'gastos': filas('gastos', (g) => {'categoria': 'lavado', 'valor_cop': g['valor'], 'estado': g['estado'], 'fecha': '2026-12-01'}),
        }, [], yo: 'd', rol: 'dueno');
        expect(e.saldo('c'), (saldo: k['saldo'], porConfirmar: k['por_confirmar']));
      });
    }
  });

  test('la fecha es la de Bogotá, no la del celular', () {
    expect(fechaBogota(DateTime.parse('2026-12-20T04:59:00Z')), '2026-12-19');
    expect(fechaBogota(DateTime.parse('2026-12-20T05:00:00Z')), '2026-12-20');
  });

  test('turnos cruzados: quién choca, y al corregir vuelve a contar (RN-16)', () {
    Fila turno(String id, String v, String c, String desde, {String? hasta, bool apartado = false}) => {
          'id': id, 'vehiculo_id': v, 'conductor_id': c, 'abierto_en': '2026-12-20T$desde:00Z', 'cerrado_en': hasta == null ? null : '2026-12-20T$hasta:00Z',
          'estado': hasta == null ? 'abierto' : 'cerrado', 'por_revisar': apartado, 'cuota_cop': 90000, 'fecha_jornada': '2026-12-20', 'km_inicio': 1};
    final filas = {
      'turnos': {for (final t in [
        turno('a', 'v', 'x', '10:00', hasta: '18:00'),
        turno('b', 'v', 'y', '15:00', hasta: '20:00', apartado: true),
        turno('justo', 'v', 'z', '19:30', hasta: '22:00'), // 30 minutos se toleran
        turno('lejos', 'w', 'z', '10:00', hasta: '18:00'),
        turno('persona', 'w', 'y', '12:00', hasta: '16:00'),
      ]) t['id'] as String: t},
      'cierres': {'k': <String, Object?>{'id': 'k', 'turno_id': 'a', 'cerrado_en': '2026-12-20T18:00:00Z', 'km_fin': 9}},
    };
    Cambio c(String tabla, String op, String id, Fila d) => Cambio(tabla, op, id, d, hechoEn: '');
    final corregir = [c('cierres', 'anular', 'k', {'motivo_anulacion': 'x'}), c('cierres', 'insert', 'k2', {'turno_id': 'a', 'cerrado_en': '2026-12-20T15:00:00Z', 'km_fin': 9})];
    final anular = c('turnos', 'anular', 'persona', {'motivo_anulacion': 'x'});
    Estado con(List<Cambio> cola) => Estado(filas, cola, yo: 'd', rol: 'dueno');
    final e = con([]);
    expect([for (final o in e.cruzados(e.fila('turnos', 'b')!)) o['id']], ['a', 'persona']);
    expect(con(corregir).fila('turnos', 'b')!['por_revisar'], isTrue); // falta el otro
    final bien = con([...corregir, anular]);
    expect((bien.fila('turnos', 'b')!['por_revisar'], bien.saldo('y').saldo, bien.saldo('x').saldo), (false, 90000, 90000));
  });

  test('metas: la de todos los días, la de un solo día y quitarla (0)', () {
    Fila m(String id, String desde, int v, {bool solo = false}) => {'id': id, 'conductor_id': 'c', 'desde': desde, 'solo_dia': solo, 'meta_cop': v, 'creado_en': id};
    final e = Estado({'metas': {for (final x in [m('1', '2026-12-01', 80000), m('2', '2026-12-10', 120000, solo: true), m('3', '2026-12-20', 0)]) x['id'] as String: x}}, [], yo: 'c', rol: 'conductor');
    expect([for (final d in ['2026-11-30', '2026-12-09', '2026-12-10', '2026-12-11', '2026-12-20']) e.meta('c', d)?['meta_cop']], [null, 80000, 120000, 80000, null]);
  });

  test('mantenimiento por meses: fin de mes, y lo que llegue primero', () {
    String dia(int d) => fechaBogota(DateTime.now().add(Duration(days: d)));
    Estado con(Fila m, {int km = 1000, List<Fila> gastos = const []}) => Estado({
          'vehiculos': {'v': {'id': 'v', 'km_actual': km}},
          'mantenimientos': {'m': {'id': 'm', 'vehiculo_id': 'v', 'ultimo_km': 0, ...m}},
          'gastos': {for (final g in gastos) g['id'] as String: {'vehiculo_id': 'v', 'mantenimiento_id': 'm', 'valor_cop': 1, ...g}},
        }, [], yo: 'd', rol: 'dueno');
    int nivel(Estado e) => e.cuandoToca(e.fila('mantenimientos', 'm')!).nivel;
    expect(nivel(con({'cada_km': 5000, 'cada_meses': 1, 'ultima_fecha': dia(-40)})), 2);
    expect(nivel(con({'cada_km': 1400, 'ultima_fecha': dia(0)})), 1);
    expect(nivel(con({'cada_km': 5000, 'ultima_fecha': dia(0)})), 0);
    final viejo = {'cada_meses': 1, 'ultima_fecha': dia(-400)};
    expect(nivel(con(viejo, gastos: [{'id': 'g', 'fecha': dia(0), 'estado': 'confirmado'}])), 0);
    expect(nivel(con(viejo, gastos: [{'id': 'g', 'fecha': dia(0), 'estado': 'rechazado'}])), 2);
    final e = con({'cada_meses': 1, 'ultima_fecha': '2027-01-31'});
    expect(e.cuandoToca(e.fila('mantenimientos', 'm')!).texto, contains('28 feb'));
  });

  test('pesos y números', () {
    expect([pesos(0), pesos(999), pesos(20000), pesos(-1234567)], ['\$0', '\$999', '\$20.000', '-\$1.234.567']);
    expect([numero('80.000'), numero(''), numero('99999999999')], [80000, null, null]);
  });

  test('la tarifa vigente y la del domingo', () {
    final e = Estado({
      'tarifas': {
        'a': {'vehiculo_id': 'v', 'franja': 'completo', 'desde': '2026-01-01', 'cuota_cop': 80000},
        'b': {'vehiculo_id': 'v', 'franja': 'completo', 'desde': '2026-06-01', 'cuota_cop': 90000, 'cuota_domingo_cop': 60000},
      }
    }, [], yo: 'd', rol: 'dueno');
    expect([e.tarifa('v', '2025-12-31'), e.tarifa('v', '2026-05-31'), e.tarifa('v', '2026-12-19'), e.tarifa('v', '2026-12-20')], [null, 80000, 90000, 60000]);
  });

  test('la base queda cifrada y sin la llave no abre', () {
    final d = Directory.systemTemp.createTempSync('taxitag_cifrada_'), ruta = '${d.path}/x.db';
    addTearDown(() => d.deleteSync(recursive: true));
    Base(ruta, 'ab' * 32)..guardar({'vehiculos': [{'id': '1', 'placa': 'SECRETA'}]}, 5, desdeCero: true)..cerrar();
    expect(latin1.decode(File(ruta).readAsBytesSync()).contains('SECRETA'), isFalse);
    expect(() => Base(ruta, 'cd' * 32), throwsA(anything));
    final b = Base(ruta, 'ab' * 32);
    expect((b.cursor, b.filas()['vehiculos']!['1']!['placa']), (5, 'SECRETA'));
    b.cerrar();
  });
}
