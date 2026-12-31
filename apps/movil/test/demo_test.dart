// La demostración (CAM-10): el servidor simulado y su recorrido.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taxitag/datos/nucleo.dart';
import 'package:taxitag/demo/api_demo.dart';
import 'package:taxitag/demo/datos_demo.dart';
import 'package:taxitag/dominio/formato.dart';
import 'package:taxitag/main.dart';

import 'ayudas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Celular celular;
  setUp(() => celular = Celular());
  tearDown(() => celular.botar());
  ApiDemo servidor() => ApiDemo(carpeta: celular.carpeta);
  Future<Nucleo> como(String quien, ApiDemo api) async {
    final n = celular.encender(api);
    await n.entrar(quien, 'demo');
    await n.sincronizar();
    expect(n.error, isNull);
    return n;
  }

  test('cada persona recibe solo lo suyo, y las cuentas cuadran', () async {
    final api = servidor(), hoy = fechaBogota(DateTime.now());
    final d = await como('dueno', api);
    expect(d.estado.taxis, hasLength(4));
    expect(d.estado.modelos, hasLength(30));
    expect(d.estado.filas('cuaderno'), isEmpty);
    expect(d.estado.meta('julian', hoy), isNotNull);
    expect(d.estado.meta('marta', hoy), isNull);
    expect(d.estado.saldo('marta').porConfirmar, lessThan(0));
    expect(d.estado.asuntos('t4').first.texto, startsWith('Parado'));
    await d.salir();
    final m = await como('marta', api);
    expect(m.estado.filas('turnos').map((t) => t['conductor_id']).toSet(), {'marta'});
    expect(m.estado.filas('usuarios').where((u) => u['rol'] == 'conductor'), hasLength(1));
    expect(m.estado.meta('marta', hoy), isNotNull);
    await m.salir();
    expect((await como('admin', api)).estado.filas('metas'), isEmpty);
  });

  test('sin señal guarda, y al volver la otra persona lo recibe, aun después de cerrar la app', () async {
    var api = servidor();
    final m = await como('marta', api);
    api.senal = false;
    m.registrar([(tabla: 'gastos', operacion: 'insert', id: 'g-nuevo', datos: {'vehiculo_id': 't1', 'conductor_id': 'marta', 'categoria': 'repuesto', 'descripcion': 'Bombillo', 'valor_cop': 12000, 'fecha': '2027-01-01'})]);
    await m.sincronizar();
    expect((m.sinSenal, m.pendientes), (true, 1));
    api.senal = true;
    await m.sincronizar();
    expect(m.pendientes, 0);
    await m.salir();
    api = servidor(); // la app se cerró y volvió a abrir
    final d = await como('dueno', api);
    expect(d.estado.gastosPorAprobar.map((g) => g['id']), contains('g-nuevo'));
  });

  test('compartir y dejar de compartir la meta', () async {
    final api = servidor(), hoy = fechaBogota(DateTime.now());
    Future<void> compartir(bool si) async {
      final m = await como('marta', api);
      m.registrar([(tabla: 'usuarios', operacion: 'update', id: 'marta', datos: {'comparte_metas': si})]);
      await m.sincronizar();
      await m.salir();
    }
    Future<Object?> veLaDuena() async {
      final d = await como('dueno', api);
      final r = d.estado.meta('marta', hoy);
      await d.salir();
      return r;
    }
    expect(await veLaDuena(), isNull);
    await compartir(true);
    expect(await veLaDuena(), isNotNull);
    await compartir(false);
    expect(await veLaDuena(), isNull);
  });

  test('volver a empezar borra lo hecho', () async {
    final api = servidor();
    final d = await como('dueno', api);
    d.registrar([(tabla: 'vehiculos', operacion: 'update', id: 't1', datos: {'marca': 'Otra'})]);
    await d.sincronizar();
    await d.salir();
    await api.reiniciar();
    expect((await como('dueno', api)).estado.fila('vehiculos', 't1')!['marca'], 'Kia');
  });

  testWidgets('se elige una persona, se ve que es demostración y se cambia de persona', (t) async {
    await t.runAsync(() => rootBundle.loadString('assets/demo/modelos.json'));
    final api = servidor(), n = celular.encender(api);
    Future<void> tocar(Finder f) async {
      await t.tap(f);
      // Los archivos responden en el reloj de verdad y la pantalla en el de mentira: se alternan.
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    await t.pumpWidget(AppTaxitag(n, demo: api));
    await t.pumpAndSettle();
    for (final p in personasDemo) {
      await tocar(find.text(p.papel));
      expect(find.text('Demostración, datos inventados'), findsOneWidget);
      expect(find.text('Taxis El Faro'), findsOneWidget);
      for (final x in t.widgetList<NavigationDestination>(find.byType(NavigationDestination)).map((d) => d.label).toList()) {
        await tocar(find.descendant(of: find.byType(NavigationBar), matching: find.text(x)));
        expect(t.takeException(), isNull);
      }
      await tocar(find.byTooltip('Opciones de la demostración'));
      await tocar(find.text('Simular que no hay señal'));
      expect(find.textContaining('Sin señal'), findsOneWidget);
      api.senal = true;
      await tocar(find.byTooltip('Opciones de la demostración'));
      await tocar(find.text('Cambiar de persona'));
      expect(find.text('¿Con quién quiere entrar?'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
  });
}
