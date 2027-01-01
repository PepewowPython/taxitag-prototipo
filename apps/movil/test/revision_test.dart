// Revisión a fondo: cada pantalla con la letra grande, en un celular pequeño y en modo oscuro, y los casos raros que se encontraron.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taxitag/datos/nucleo.dart';
import 'package:taxitag/demo/api_demo.dart';
import 'package:taxitag/dominio/estado.dart';
import 'package:taxitag/dominio/formato.dart';
import 'package:taxitag/dominio/partes.dart';
import 'package:taxitag/pantallas/ajustes.dart';
import 'package:taxitag/pantallas/cruces.dart';
import 'package:taxitag/pantallas/cuentas.dart';
import 'package:taxitag/pantallas/diagrama.dart';
import 'package:taxitag/pantallas/gastos.dart';
import 'package:taxitag/pantallas/inicio.dart';
import 'package:taxitag/pantallas/perfil.dart';
import 'package:taxitag/pantallas/taxis.dart';
import 'package:taxitag/pantallas/turnos.dart';
import 'package:taxitag/tema.dart';

import 'ayudas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Celular celular;
  setUp(() => celular = Celular());
  tearDown(() => celular.botar());

  // Con las letras de verdad: la de las pruebas es cuadrada y mide casi el doble.
  setUpAll(() async {
    for (final (familia, archivo) in [('Inter', 'Inter.ttf'), ('SpaceGrotesk', 'SpaceGrotesk.ttf')]) {
      await (FontLoader(familia)..addFont(rootBundle.load('assets/fonts/$archivo'))).load();
    }
  });

  Future<Nucleo> como(WidgetTester t, String quien) async {
    await t.runAsync(() => rootBundle.loadString('assets/demo/modelos.json'));
    final api = ApiDemo(carpeta: celular.carpeta), n = celular.encender(api);
    await t.runAsync(() async {
      await n.entrar(quien, 'demo');
      await n.sincronizar();
    });
    return n;
  }

  // Lo que ve cada persona, pantalla por pantalla.
  Map<String, Widget Function(Nucleo)> pantallas(String quien) => {
    if (quien != 'marta') ...{
      'Inicio': (n) => Inicio(n),
      'Ficha t1': (n) => FichaTaxi(n, 't1'),
      'Ficha t4': (n) => FichaTaxi(n, 't4'),
      'Entregar t3': (n) => Entregar(n, 't3'),
      'Liquidar': (n) => Liquidar(n, 'x-t1-0'),
      'Por confirmar': (n) => PorConfirmar(n),
      'Cuenta': (n) => Cuenta(n, 'marta'),
      'Cobrar': (n) => CobrarORebajar(n, 'marta'),
      'Ajustes': (n) => Ajustes(n),
      'Taxis': (n) => Taxis(n),
      'Taxi': (n) => Taxi(n, 't1'),
      'Nuevo taxi': (n) => DatosTaxi(n),
      'Datos taxi': (n) => DatosTaxi(n, id: 't1'),
      'Cuota': (n) => CambiarCuota(n, 't1'),
      'Personas': (n) => Personas(n),
      'Persona': (n) => Persona(n, 'marta'),
      'Nueva persona': (n) => NuevaPersona(n),
      'Mantenimiento': (n) => EditarMantenimiento(n, 't1', m: n.estado.fila('mantenimientos', 'm1')),
      'Lista usual': (n) => ListaUsual(n, 't3'),
      'Papel': (n) => PonerPapel(n, 't1', 'seguro_extracontractual'),
      'Cruce': (n) => ResolverCruce(n, 'x-t1-0'),
    },
    'Gasto': (n) => AnotarGasto(n),
    'Gasto de mantenimiento': (n) => AnotarGasto(n, taxi: 't1', mantenimiento: n.estado.fila('mantenimientos', 'm1')),
    'Falla': (n) => ReportarFalla(n),
    'Rechazados': (n) => Rechazados(n),
    if (quien == 'marta') ...{
      'Inicio conductora': (n) => Inicio(n),
      'Perfil': (n) => Scaffold(body: Perfil(n)),
      'Meta': (n) => PonerMeta(n),
      'Recibir': (n) => Entregar(n, 't3', conductor: 'marta'),
      'Rebaja': (n) => CobrarORebajar(n, 'marta'),
    },
  };

  for (final quien in ['dueno', 'admin', 'marta']) {
    for (final oscuro in [false, true]) {
      testWidgets('$quien: cada pantalla cabe en 320 × 568 con la letra al doble${oscuro ? ', en modo oscuro' : ''}', (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(() {
          t.view.reset();
          t.platformDispatcher.clearTextScaleFactorTestValue();
        });
        final n = await como(t, quien), fallas = <String>[];
        void revisar(String donde) {
          final x = t.takeException();
          if (x != null) fallas.add('$donde: ${'$x'.split('\n').first}');
        }

        for (final MapEntry(key: nombre, value: hacer) in pantallas(quien).entries) {
          await t.pumpWidget(
            MaterialApp(
              theme: temaTaxitag(Brightness.light),
              darkTheme: temaTaxitag(Brightness.dark),
              themeMode: oscuro ? ThemeMode.dark : ThemeMode.light,
              home: hacer(n),
            ),
          );
          await t.pumpAndSettle();
          revisar(nombre);
          // Bajar hasta el final también debe caber.
          for (final s in t.widgetList<Scrollable>(find.byType(Scrollable)).take(1)) {
            await t.drag(find.byWidget(s), const Offset(0, -3000));
            await t.pumpAndSettle();
            revisar('$nombre, abajo');
          }
        }
        await t.pumpWidget(const SizedBox());
        expect(fallas, isEmpty);
      });
    }
  }

  testWidgets('el dibujo del taxi no se rompe en una pantalla angosta', (t) async {
    for (final ancho in [120.0, 200.0, 260.0, 900.0]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: ancho,
                height: 300,
                child: DiagramaTaxi(revisados: const [], alTocar: (_) {}),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'ancho $ancho');
    }
  });

  test('"frente" no es freno', () {
    expect(ubicar('Luz del frente dañada').parte, Parte.electrico);
    expect(ubicar('Bombillo del frente').zonas, {Zona.adelante});
    expect(ubicar('Suena al frenar').parte, Parte.frenos);
    expect(ubicar('Frenó mal y se fue de lado').parte, Parte.frenos);
  });

  test('los centavos no multiplican el valor', () {
    expect(numero('80.000'), 80000);
    expect(numero('20.000,50'), 20000);
    expect(numero('\$ 1.234.567'), 1234567);
    expect(numero('99999999999'), isNull);
  });

  test('los miles se escriben solos, sin centavos ni ceros de más', () {
    TextEditingValue v(String t, [int? c]) => TextEditingValue(text: t, selection: TextSelection.collapsed(offset: c ?? t.length));
    TextEditingValue teclear(String antes, String despues, [int? c]) => Miles().formatEditUpdate(v(antes), v(despues, c));
    expect(teclear('', '80000').text, '80.000');
    expect(teclear('20.000', '20.000,').text, '20.000', reason: 'una coma sería centavos');
    expect(teclear('20.000', '20.000.').text, '20.000');
    expect(teclear('', '0050000').text, '50.000');
    expect(teclear('999.999.999', '9999.999.999').text, '999.999.999', reason: 'más de nueve números no cabe');
    // Corregir en la mitad deja el cursor donde estaba, no al final.
    final medio = teclear('80.000', '850.000', 2);
    expect((medio.text, medio.selection.baseOffset), ('850.000', 2));
    // Borrar el punto borra el número de antes.
    final borrado = teclear('80.000', '80000', 2);
    expect((borrado.text, borrado.selection.baseOffset), ('8.000', 2));
    expect(teclear('', '20.000,50').text, '20.000', reason: 'pegado con centavos');
  });

  test('lo que no entró se describe con palabras, nunca con el nombre de la tabla', () {
    Cambio c(String tabla, String op, [Fila datos = const {}]) => Cambio(tabla, op, 'x', datos, hechoEn: '2027-01-01T00:00:00Z');
    expect(Rechazados.describir(c('movimientos', 'anular')), 'Anulación de dinero');
    expect(Rechazados.describir(c('mantenimientos', 'update', {'activo': false})), 'Cambio en un mantenimiento');
    expect(Rechazados.describir(c('dias_especiales', 'insert')), 'Día especial');
    expect(Rechazados.describir(c('algo_nuevo', 'insert')), 'Otro cambio');
  });

  test('un mantenimiento sin kilometraje ni fecha de la última vez no rompe la ficha', () {
    final e = Estado({
      'vehiculos': {'v': {'id': 'v', 'placa': 'ZZA001', 'km_actual': 1000}},
      'mantenimientos': {
        'a': {'id': 'a', 'vehiculo_id': 'v', 'nombre': 'Aceite', 'cada_km': 5000, 'ultimo_km': null, 'activo': true},
        'b': {'id': 'b', 'vehiculo_id': 'v', 'nombre': 'Batería', 'cada_meses': 24, 'ultima_fecha': null, 'activo': true},
      },
    }, [], yo: 'd', rol: 'dueno');
    expect(e.cuandoToca(e.fila('mantenimientos', 'a')!).texto, 'Toca en 5.000 km');
    expect(e.cuandoToca(e.fila('mantenimientos', 'b')!).nivel, 0);
    expect(revisados(e, 'v'), hasLength(2));
  });

  test('lo que se anota al tocar una franja vacía cae en esa misma franja', () {
    for (final z in Zona.values) {
      for (final p in z.partes) {
        if (sugerencia(p, z) case final s?) expect(ubicar(s.nombre).zonas, contains(z), reason: '${p.name} en ${z.name}: ${s.nombre}');
      }
    }
  });

  test('al recibir y al liquidar sube el kilometraje del taxi, y nunca baja', () {
    final servidor = {
      'vehiculos': {'v': {'id': 'v', 'placa': 'ZZA001', 'km_actual': 1000}},
      'turnos': {'t': {'id': 't', 'vehiculo_id': 'v', 'conductor_id': 'c', 'estado': 'abierto', 'km_inicio': 1000, 'abierto_en': '2027-01-01T10:00:00Z', 'fecha_jornada': '2027-01-01'}},
    };
    Cambio cierre(int km) => Cambio('cierres', 'insert', 'z$km', {'turno_id': 't', 'cerrado_en': '2027-01-01T20:00:00Z', 'km_fin': km}, hechoEn: '');
    expect(Estado(servidor, [cierre(1250)], yo: 'd', rol: 'dueno').fila('vehiculos', 'v')!['km_actual'], 1250);
    expect(Estado(servidor, [cierre(900)], yo: 'd', rol: 'dueno').fila('vehiculos', 'v')!['km_actual'], 1000);
    final recibir = Cambio('turnos', 'insert', 'u', {'vehiculo_id': 'v', 'conductor_id': 'x', 'abierto_en': '2027-01-01T21:00:00Z', 'km_inicio': 1300}, hechoEn: '');
    expect(Estado(servidor, [recibir], yo: 'd', rol: 'dueno').fila('vehiculos', 'v')!['km_actual'], 1300);
  });

  test('celular o correo para entrar', () {
    for (final bien in ['3001234567', '300 123 4567', '+57 300 123 4567', '573001234567', 'ana@correo.com']) {
      expect(usuarioValido(bien), isTrue, reason: bien);
    }
    for (final mal in ['juan', '12345', '6041234567', '30012345678', 'ana@', 'ana@correo']) {
      expect(usuarioValido(mal), isFalse, reason: mal);
    }
  });

  group('en la demostración', () {
    Future<void> tocar(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('no deja entregar un taxi que ya está en la calle', (t) async {
      final n = await como(t, 'admin');
      await t.pumpWidget(MaterialApp(home: Entregar(n, 't1')));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '152300');
      expect(find.textContaining('Lo tiene Marta Quintero'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Entregar')).onPressed, isNull);
      expect(n.pendientes, 0);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('un kilometraje con un número de más se pregunta, y al liquidar el aceite queda vencido', (t) async {
      final n = await como(t, 'dueno');
      expect(n.estado.cuandoToca(n.estado.fila('mantenimientos', 'm1')!).nivel, 1);
      await t.pumpWidget(MaterialApp(home: Liquidar(n, 'x-t1-0')));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '1526000');
      await t.pump();
      await tocar(t, find.widgetWithText(FilledButton, 'Liquidar'));
      expect(find.text('¿El kilometraje está bien?'), findsOneWidget);
      await tocar(t, find.text('Revisar'));
      expect(n.pendientes, 0);
      await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '152600');
      await t.pump();
      await tocar(t, find.widgetWithText(FilledButton, 'Liquidar'));
      await t.runAsync(n.sincronizar);
      expect(n.estado.fila('vehiculos', 't1')!['km_actual'], 152600);
      expect(n.estado.cuandoToca(n.estado.fila('mantenimientos', 'm1')!).nivel, 2);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('quien conduce y administra ve qué taxi ya tiene otra persona', (t) async {
      final n = await como(t, 'dueno');
      await t.runAsync(() async {
        n.registrar([(tabla: 'usuarios', operacion: 'update', id: 'dueno', datos: {'conduce': true})]);
        await n.sincronizar();
      });
      await t.pumpWidget(MaterialApp(home: Scaffold(body: MiTurno(n))));
      await t.pumpAndSettle();
      expect(find.text('Lo tiene Marta Quintero'), findsOneWidget);
      expect(find.text('Lo tiene Julián Ossa'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('los diálogos caben con la letra al doble', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        t.view.reset();
        t.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final n = await como(t, 'dueno');
      await t.pumpWidget(MaterialApp(theme: temaTaxitag(Brightness.light), home: Cuenta(n, 'marta')));
      await t.pumpAndSettle();
      await tocar(t, find.text('Registrar abono'));
      expect(t.takeException(), isNull);
      // Sin valor, Guardar se ve apagado.
      expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Guardar')).onPressed, isNull);
      await tocar(t, find.text('Cancelar'));
      await t.pumpWidget(MaterialApp(theme: temaTaxitag(Brightness.light), home: PorConfirmar(n)));
      await t.pumpAndSettle();
      await tocar(t, find.text('No lo recibí').first);
      expect(t.takeException(), isNull);
      expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Guardar')).onPressed, isNull);
      await tocar(t, find.text('Cancelar'));
      await t.pumpWidget(const SizedBox());
    });
  });
}
