import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taxitag/datos/api.dart';
import 'package:taxitag/dominio/estado.dart';
import 'package:taxitag/dominio/formato.dart';
import 'package:taxitag/main.dart';
import 'package:taxitag/pantallas/ajustes.dart';
import 'package:taxitag/pantallas/cuentas.dart';

import 'ayudas.dart';

const _filas = {
  'empresas': [{'id': 'e', 'nombre': 'El Faro', 'tope_rebaja_cop': 0}],
  'usuarios': [
    {'id': 'adm', 'nombre': 'Ana Admin', 'rol': 'administrador', 'conduce': false, 'activo': true},
    {'id': 'con', 'nombre': 'Caro Conduce', 'rol': 'conductor', 'conduce': true, 'activo': true},
  ],
  'vehiculos': [{'id': 'v', 'placa': 'ZZA001', 'marca': 'Kia', 'km_actual': 80000, 'activo': true}],
  'habilitaciones': [{'id': 'h', 'vehiculo_id': 'v', 'conductor_id': 'con', 'hasta': null}],
  'tarifas': [{'id': 't', 'vehiculo_id': 'v', 'franja': 'completo', 'desde': '2020-01-01', 'cuota_cop': 90000}],
};

/// Servidor mínimo: acepta el ingreso, entrega las filas y responde según [rechazar].
class Servidor {
  bool senal = true, rechazar = false;
  String rol = 'administrador';
  Map<String, Object> filas = _filas;
  final pedidos = <(String, Map<String, Object?>)>[];
  final lotes = <Map<String, Object?>>[];

  late final api = Api('http://x', MockClient((r) async {
    if (!senal) throw const SocketException('sin red');
    http.Response json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
    if (r.url.path.endsWith('login')) {
      return json({'acceso': 'a', 'refresh_token': 'r', 'rol': rol, 'dispositivo_id': 'd',
        'usuario': {'id': 'adm', 'empresa': 'El Faro', 'conduce': false}});
    }
    if (r.url.path.endsWith('codigo') || r.url.path.endsWith('usuarios') || r.url.path.endsWith('empresa')) {
      final c = r.body.isEmpty ? <String, Object?>{} : jsonDecode(r.body) as Map<String, Object?>;
      pedidos.add((r.url.path, c));
      return json({'codigo': 'ABCD-2345', 'usuario': c['usuario'] ?? '3001234567', 'empresa_id': 'e'});
    }
    if (r.url.path.endsWith('push')) {
      final lote = jsonDecode(r.body) as Map<String, Object?>;
      lotes.add(lote);
      return json({'resultados': [for (var i = 0; i < (lote['cambios'] as List).length; i++)
        {'indice': i, 'estado': rechazar ? 'rechazado' : 'aplicado', if (rechazar) 'motivo': 'RN-19: no está habilitado'}]});
    }
    return json({'cambios': r.url.query.contains('cursor=0') ? filas : {}, 'siguiente_cursor': 9, 'hay_mas': false});
  }));
}

void main() {
  late Celular celular;
  late Servidor s;
  setUp(() { celular = Celular(); s = Servidor(); });
  tearDown(() => celular.botar());

  Future<void> entrar(WidgetTester t) async {
    await t.pumpWidget(AppTaxitag(celular.encender(s.api)));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Correo o teléfono'), 'admin');
    await t.enterText(find.widgetWithText(TextField, 'Clave'), 'x');
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();
  }

  Future<void> entregar(WidgetTester t) async {
    await t.tap(find.text('ZZA 001'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '80100');
    await t.tap(find.widgetWithText(FilledButton, 'Entregar'));
    await t.pumpAndSettle();
  }

  testWidgets('sin señal: entregar, cerrar la app, liquidar y ver quién debe', (t) async {
    await entrar(t);
    s.senal = false;
    await entregar(t);
    expect(find.textContaining('Caro Conduce\nDesde'), findsOneWidget);
    expect(find.textContaining('1 por enviar'), findsOneWidget);

    // Se cierra la app y se abre de nuevo, todavía sin señal.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(AppTaxitag(celular.encender(s.api), key: UniqueKey()));
    await t.pumpAndSettle();
    await t.tap(find.text('ZZA 001'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '80300');
    await t.enterText(find.widgetWithText(TextField, 'Entrega'), '70000');
    await t.pump();
    expect(find.text('Recorrió 200 km'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Queda debiendo \$20\.000')), findsOneWidget);
    await t.ensureVisible(find.widgetWithText(FilledButton, 'Liquidar'));
    await t.tap(find.widgetWithText(FilledButton, 'Liquidar'));
    await t.pumpAndSettle();
    expect(find.text('Libre'), findsOneWidget);
    await t.tap(find.text('Quién debe'));
    await t.pumpAndSettle();
    expect(find.text('Le deben \$20.000'), findsOneWidget);

    // Vuelve la señal: sale todo, con cierre y entrega en el mismo grupo.
    s.senal = true;
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    final cambios = (s.lotes.single['cambios'] as List).cast<Map<String, Object?>>();
    expect([for (final c in cambios) c['tabla']], ['turnos', 'cierres', 'movimientos']);
    expect(cambios[1]['grupo'], allOf(isNotNull, cambios[2]['grupo']));
    expect(find.textContaining('por enviar'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('lo rechazado se avisa, no cuenta y se puede descartar', (t) async {
    await entrar(t);
    s.rechazar = true;
    await entregar(t);
    expect(find.text('Libre'), findsOneWidget);
    await t.tap(find.text('1 registro no entró'));
    await t.pumpAndSettle();
    expect(find.textContaining('no está habilitado'), findsOneWidget);
    await t.tap(find.text('Descartar'));
    await t.pumpAndSettle();
    expect(find.text('Descartar'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Map<String, Object> cruce({bool cerrado = false}) {
    String hace(int h) => DateTime.now().toUtc().subtract(Duration(hours: h)).toIso8601String();
    Map<String, Object?> turno(String id, String c, int desde, int km, bool aparte) => {
          'id': id, 'vehiculo_id': 'v', 'conductor_id': c, 'franja': 'completo', 'cuota_cop': 90000, 'km_inicio': km, 'abierto_en': hace(desde),
          'fecha_jornada': '2026-12-20', 'estado': 'abierto', 'por_revisar': aparte};
    return {
      ..._filas,
      'usuarios': [..._filas['usuarios']! as List, {'id': 'leo', 'nombre': 'Leo Turno', 'rol': 'conductor', 'conduce': true, 'activo': true}],
      'turnos': [
        {...turno('t1', 'con', 15, 80000, false), if (cerrado) ...{'estado': 'cerrado', 'cerrado_en': hace(1)}},
        turno('t2', 'leo', 5, 80200, true),
      ],
      if (cerrado) 'cierres': [{'id': 'k', 'turno_id': 't1', 'cerrado_en': hace(1), 'km_fin': 80200}],
    };
  }

  testWidgets('sin señal: decir a qué hora terminó el que faltaba resuelve el cruce', (t) async {
    s.filas = cruce();
    await entrar(t);
    s.senal = false;
    await tocar(t, find.text('Se cruza con otro turno y todavía no cuenta.'));
    expect(find.textContaining('todavía no cuenta'), findsOneWidget);
    expect(find.text('Decir a qué hora terminó'), findsOneWidget); // solo el que empezó primero
    await tocar(t, find.text('Decir a qué hora terminó'));
    expect(find.text('80.200'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '100');
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Es menor que el de salida'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '80200');
    await tocar(t, find.text('Guardar'));
    expect(find.text('Cruce resuelto'), findsOneWidget);
    expect(find.text('Por atender'), findsNothing);
    expect(find.textContaining('Leo Turno\nDesde'), findsOneWidget);
    await t.tap(find.text('Quién debe'));
    await t.pumpAndSettle();
    expect(find.text('Le deben \$90.000'), findsOneWidget);
    s.senal = true;
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect([for (final c in s.lotes.single['cambios'] as List) '${c['tabla']} ${c['operacion']}'], ['cierres insert']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('corregir un cierre anula el anterior, y el administrador no anula lo cerrado', (t) async {
    s.filas = cruce(cerrado: true);
    await entrar(t);
    s.senal = false;
    await tocar(t, find.text('Se cruza con otro turno y todavía no cuenta.'));
    expect(find.text('Ya está cerrado: solo el dueño lo puede anular.'), findsOneWidget);
    expect(find.text('Anular este turno'), findsOneWidget);
    await tocar(t, find.text('Corregir a qué hora terminó'));
    await tocar(t, find.text('Guardar'));
    expect(find.text('Cruce resuelto'), findsOneWidget);
    s.senal = true;
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    final c = (s.lotes.single['cambios'] as List).cast<Map<String, Object?>>();
    expect([for (final x in c) '${x['tabla']} ${x['operacion']}'], ['cierres anular', 'cierres insert']);
    expect(c[0]['grupo'], allOf(isNotNull, c[1]['grupo']));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('anular el que sobra pide motivo y resuelve el cruce', (t) async {
    s.filas = cruce();
    await entrar(t);
    s.senal = false;
    await tocar(t, find.text('Se cruza con otro turno y todavía no cuenta.'));
    await tocar(t, find.text('Anular este turno').last);
    await tocar(t, find.text('Anular'));
    expect(find.text('¿Anular este turno?'), findsOneWidget); // sin motivo no sigue
    await t.enterText(find.widgetWithText(TextField, 'Motivo'), 'Está repetido');
    await t.pump();
    await tocar(t, find.text('Anular'));
    expect(find.text('Cruce resuelto'), findsOneWidget);
    expect(find.text('Por atender'), findsNothing);
    expect(find.textContaining('Caro Conduce\nDesde'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el conductor ve y liquida su turno apartado', (t) async {
    final f = cruce();
    s.filas = {...f, 'turnos': [{...(f['turnos']! as List).last as Map<String, Object?>, 'conductor_id': 'adm'}]};
    s.rol = 'conductor';
    await entrar(t);
    s.senal = false;
    expect(find.text('Tiene el ZZA 001'), findsOneWidget);
    expect(find.textContaining('Se cruza con otro turno'), findsOneWidget);
    await tocar(t, find.text('Liquidar'));
    await t.enterText(find.widgetWithText(TextField, 'Kilometraje'), '80300');
    await tocar(t, find.widgetWithText(FilledButton, 'Liquidar'));
    expect(find.text('Tiene el ZZA 001'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  Future<List<String>> enviado(WidgetTester t) async {
    s.senal = true;
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    return [for (final l in s.lotes) for (final c in l['cambios'] as List) '${c['tabla']} ${c['operacion']}'];
  }

  Future<void> ver(WidgetTester t, Finder f) =>
      t.scrollUntilVisible(f, 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);

  testWidgets('conductor sin señal: pone su meta, lleva su cuaderno y decide si la comparte', (t) async {
    s.rol = 'conductor';
    s.filas = {
      ..._filas,
      'habilitaciones': [{'id': 'h', 'vehiculo_id': 'v', 'conductor_id': 'adm', 'hasta': null}],
      'turnos': [{'id': 't1', 'vehiculo_id': 'v', 'conductor_id': 'adm', 'franja': 'completo', 'cuota_cop': 90000, 'km_inicio': 1, 'estado': 'abierto', 'por_revisar': false,
        'abierto_en': DateTime.now().toUtc().toIso8601String(), 'fecha_jornada': fechaBogota(DateTime.now())}],
    };
    await entrar(t);
    s.senal = false;
    await t.tap(find.text('Perfil'));
    await t.pumpAndSettle();
    await tocar(t, find.text('Poner una meta diaria'));
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Escriba cuánto'), findsOneWidget);
    await t.enterText(find.byType(TextField), '80000');
    await t.pump();
    expect(find.textContaining(r'necesita recoger $170.000'), findsOneWidget);
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining(r'Le faltan $90.000 para cubrir la cuota'), findsOneWidget);
    Future<void> anotar(String boton, String valor) async {
      await tocar(t, find.text(boton));
      await t.enterText(find.widgetWithText(TextField, 'Valor'), valor);
      await t.pump();
      await tocar(t, find.text('Guardar'));
    }
    await anotar('+ Recogí', '150000');
    await anotar('− Gasté', '20000');
    expect(find.textContaining(r'Lleva $40.000 libres. Le faltan $40.000'), findsOneWidget);
    await anotar('+ Recogí', '40000');
    expect(find.textContaining('¡Meta cumplida!'), findsOneWidget);
    final compartir = find.byType(Switch);
    expect(t.widget<Switch>(compartir).value, isFalse); // apagado de fábrica
    await tocar(t, compartir);
    expect(t.widget<Switch>(compartir).value, isTrue);
    expect(await enviado(t), ['metas insert', 'cuaderno insert', 'cuaderno insert', 'cuaderno insert', 'usuarios update']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el gasto del conductor no se guarda sin precio, y llega por aprobar', (t) async {
    s.rol = 'conductor';
    s.filas = {..._filas, 'habilitaciones': [{'id': 'h', 'vehiculo_id': 'v', 'conductor_id': 'adm', 'hasta': null}]};
    await entrar(t);
    s.senal = false;
    await ver(t, find.text('Anotar gasto del taxi'));
    await tocar(t, find.text('Anotar gasto del taxi'));
    await tocar(t, find.text('Tipo de gasto'));
    await tocar(t, find.text('Repuesto').last);
    await t.enterText(find.widgetWithText(TextField, 'Qué se hizo o se compró'), 'Bombillo');
    await ver(t, find.text('Guardar'));
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Sin precio no se puede guardar'), findsOneWidget);
    await ver(t, find.widgetWithText(TextField, 'Precio'));
    await t.enterText(find.widgetWithText(TextField, 'Precio'), '25000');
    await ver(t, find.text('Guardar'));
    await tocar(t, find.text('Guardar'));
    await t.tap(find.text('Mi cuenta'));
    await t.pumpAndSettle();
    expect(find.text('Gasto: Bombillo'), findsOneWidget);
    expect(find.textContaining('por confirmar'), findsWidgets);
    expect(await enviado(t), ['gastos insert']);
    final d = ((s.lotes.single['cambios'] as List).single as Map)['datos'] as Map;
    expect((d['valor_cop'], d['conductor_id'], d['categoria']), (25000, 'adm', 'repuesto'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('dueño: avisa lo que toca, pide el precio al hacerlo, cierra una falla y ve cuánto deja', (t) async {
    final hoy = fechaBogota(DateTime.now());
    s.rol = 'dueno';
    s.filas = {
      ..._filas,
      'mantenimientos': [{'id': 'm', 'vehiculo_id': 'v', 'nombre': 'Aceite', 'cada_km': 5000, 'ultimo_km': 74000, 'ultima_fecha': '2026-01-01', 'activo': true}],
      'papeles': [{'id': 'p', 'vehiculo_id': 'v', 'tipo': 'soat', 'vence': fechaBogota(DateTime.now().add(const Duration(days: 10)))}],
      'novedades': [{'id': 'f', 'vehiculo_id': 'v', 'descripcion': 'Suena el freno', 'parado': false, 'desde': '2026-12-01T12:00:00Z', 'creado_por': 'con'}],
      'turnos': [{'id': 't1', 'vehiculo_id': 'v', 'conductor_id': 'con', 'cuota_cop': 90000, 'km_inicio': 1, 'estado': 'cerrado', 'por_revisar': false,
        'abierto_en': '${hoy}T12:00:00Z', 'cerrado_en': '${hoy}T20:00:00Z', 'fecha_jornada': hoy}],
    };
    await entrar(t);
    s.senal = false;
    expect(find.textContaining('Falla: Suena el freno\ny 2 más'), findsOneWidget);
    await tocar(t, find.textContaining('Suena el freno'));
    expect(find.text(r'Este mes deja $90.000'), findsOneWidget);
    await ver(t, find.text('Arreglada')); // queda debajo del dibujo del taxi
    await tocar(t, find.text('Arreglada'));
    await ver(t, find.text('Guardar'));
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Sin precio no se puede guardar'), findsOneWidget);
    await t.scrollUntilVisible(find.byType(Switch), -200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await tocar(t, find.byType(Switch)); // no costó nada
    await tocar(t, find.text('Guardar'));
    await t.scrollUntilVisible(find.text('Ninguna abierta.'), -200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    expect(find.text('Pasado por 1.000 km'), findsOneWidget);
    await t.pump(const Duration(seconds: 3)); // se quita el aviso, que tapa el botón de abajo
    await t.pumpAndSettle();
    await ver(t, find.text('Se hizo'));
    await tocar(t, find.text('Se hizo'));
    await t.enterText(find.widgetWithText(TextField, 'Precio'), '40000');
    await ver(t, find.text('Guardar'));
    await tocar(t, find.text('Guardar'));
    await t.scrollUntilVisible(find.text(r'Este mes deja $50.000'), -200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await ver(t, find.text('Toca en 5.000 km'));
    await ver(t, find.text('vence en 10 días'));
    expect(find.text('vence en 10 días'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Mis taxis'));
    await t.pumpAndSettle();
    expect(find.text(r'Dejan $50.000'), findsOneWidget);
    expect(await enviado(t), ['novedades cerrar', 'gastos insert']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('dueño: lista usual, papel con costo y aprobar un gasto', (t) async {
    s.rol = 'dueno';
    s.filas = {..._filas, 'gastos': [{'id': 'g', 'vehiculo_id': 'v', 'conductor_id': 'con', 'categoria': 'repuesto', 'descripcion': 'Correa', 'valor_cop': 30000, 'fecha': '2026-12-20', 'estado': 'pendiente'}]};
    await entrar(t);
    s.senal = false;
    await tocar(t, find.text('1 gasto por aprobar'));
    expect(find.text(r'Correa · $30.000'), findsOneWidget);
    await tocar(t, find.text('Aprobar'));
    expect(find.text('No hay nada por confirmar.'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Mis taxis'));
    await t.pumpAndSettle();
    await tocar(t, find.text('ZZA 001'));
    await ver(t, find.text('Empezar con la lista usual'));
    await tocar(t, find.text('Empezar con la lista usual'));
    await tocar(t, find.text('Agregar 7'));
    await ver(t, find.text('SOAT'));
    await tocar(t, find.text('SOAT'));
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Elija la fecha'), findsOneWidget);
    await tocar(t, find.text('Vence'));
    await tocar(t, find.text('Aceptar').evaluate().isEmpty ? find.text('ACEPTAR') : find.text('Aceptar'));
    await t.enterText(find.byType(TextField), '600000');
    await tocar(t, find.text('Guardar'));
    await ver(t, find.text('vence hoy'));
    expect(find.text('vence hoy'), findsOneWidget);
    expect(await enviado(t), ['gastos decidir', for (var i = 0; i < 7; i++) 'mantenimientos insert', 'papeles insert', 'gastos insert']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('crear la empresa: revisa los datos, no se repite y entra como dueño', (t) async {
    s.rol = 'dueno';
    await t.pumpWidget(AppTaxitag(celular.encender(s.api)));
    await t.pumpAndSettle();
    await tocar(t, find.text('Crear mi empresa'));
    Future<void> escribir(String campo, String v) => t.enterText(find.widgetWithText(TextField, campo), v);
    final crear = find.widgetWithText(FilledButton, 'Crear empresa');
    await tocar(t, crear);
    expect(find.text('Llene todos los datos.'), findsOneWidget);
    await escribir('Nombre de la empresa', 'Taxis Uno');
    await escribir('Su nombre', 'Olga Prueba');
    await escribir('Su celular o correo', '320 555 0001');
    await escribir('Cree su clave', 'corta');
    await tocar(t, crear);
    expect(find.text('La clave debe tener al menos 8 caracteres.'), findsOneWidget);
    await escribir('Cree su clave', 'clave-olga-1');
    await tocar(t, find.text('También manejo'));
    s.senal = false;
    await tocar(t, crear);
    expect(find.textContaining('No hay conexión'), findsOneWidget);
    expect(s.pedidos, isEmpty);
    s.senal = true;
    await tocar(t, crear);
    expect(s.pedidos.single.$2, containsPair('conduce', true));
    expect(s.pedidos.single.$2, containsPair('empresa', 'Taxis Uno'));
    expect(find.text('ZZA 001'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('sin señal: el dueño agrega un taxi completo y lo entrega', (t) async {
    s.rol = 'dueno';
    await entrar(t);
    s.senal = false;
    await tocar(t, find.byTooltip('Ajustes'));
    await tocar(t, find.text('Taxis'));
    expect(find.text('Cuota \$90.000 · 1 persona'), findsOneWidget);
    await tocar(t, find.text('Agregar taxi'));
    Future<void> escribir(String campo, String v) => t.enterText(find.widgetWithText(TextField, campo), v);
    await escribir('Placa', 'zza001');
    await t.scrollUntilVisible(find.widgetWithText(FilledButton, 'Agregar taxi'), 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await tocar(t, find.widgetWithText(FilledButton, 'Agregar taxi'));
    expect(find.text('Ya hay un taxi con esa placa.'), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(0, 1500));
    await t.pumpAndSettle();
    await escribir('Placa', 'zzb 777');
    await escribir('Kilometraje', '45000');
    await escribir('Cuota por turno', '95000');
    await t.scrollUntilVisible(find.text('Caro Conduce'), 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await tocar(t, find.text('Caro Conduce'));
    await t.scrollUntilVisible(find.widgetWithText(FilledButton, 'Agregar taxi'), 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await tocar(t, find.widgetWithText(FilledButton, 'Agregar taxi'));
    expect(find.text('Cuota \$95.000 · 1 persona'), findsOneWidget);

    // Su ficha: cambia la cuota y quita al conductor.
    await tocar(t, find.text('ZZB 777'));
    await tocar(t, find.text('Cuota \$95.000'));
    await escribir('Cuota por turno', '100000');
    await tocar(t, find.text('Guardar'));
    expect(find.text('Cuota \$100.000'), findsOneWidget);
    await tocar(t, find.text('Caro Conduce'));
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await tocar(t, find.text('Caro Conduce'));
    for (var i = 0; i < 3; i++) {
      await tocar(t, find.byType(BackButton));
    }
    await tocar(t, find.text('ZZB 777'));
    expect(find.text('El último fue 45.000'), findsOneWidget);
    expect(find.text('100.000'), findsOneWidget);

    s.senal = true;
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    final c = (s.lotes.first['cambios'] as List).cast<Map<String, Object?>>();
    expect([for (final x in c) '${x['tabla']} ${x['operacion']}'], [
      'vehiculos insert', 'lecturas_km insert', 'tarifas insert', 'habilitaciones insert',
      'tarifas insert', 'habilitaciones cerrar', 'habilitaciones insert',
    ]);
    expect({for (final x in c.take(4)) x['grupo']}.single, isNotNull);
    expect((c[0]['datos'] as Map)['placa'], 'ZZB777');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el administrador agrega conductores, no pone cuotas ni toca al dueño', (t) async {
    await entrar(t);
    await tocar(t, find.byTooltip('Ajustes'));
    await tocar(t, find.text('Personas'));
    await tocar(t, find.text('Agregar persona'));
    expect(find.text('Qué hace'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Nora Nueva');
    await t.enterText(find.widgetWithText(TextField, 'Celular o correo'), '300 123 4567');
    s.senal = false;
    await tocar(t, find.text('Agregar y dar código'));
    expect(find.textContaining('No hay señal'), findsOneWidget);
    s.senal = true;
    await tocar(t, find.text('Agregar y dar código'));
    expect(find.text('ABCD-2345'), findsOneWidget);
    expect(s.pedidos.single.$2, containsPair('rol', 'conductor'));
    await tocar(t, find.text('Listo'));

    await tocar(t, find.text('Caro Conduce'));
    expect(find.text('Desactivar persona'), findsOneWidget);
    await tocar(t, find.byType(BackButton));
    await tocar(t, find.byType(BackButton));
    await tocar(t, find.text('Taxis'));
    await tocar(t, find.text('ZZA 001'));
    expect(find.textContaining('La cuota la pone el dueño'), findsOneWidget);
    await tocar(t, find.textContaining('Cuota \$90.000'));
    expect(find.text('Cuota por turno'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('entrar por primera vez con un código', (t) async {
    await t.pumpWidget(AppTaxitag(celular.encender(s.api)));
    await t.pumpAndSettle();
    await tocar(t, find.text('Tengo un código'));
    await t.enterText(find.widgetWithText(TextField, 'Correo o teléfono'), '3001234567');
    await t.enterText(find.widgetWithText(TextField, 'Código'), 'abcd2345');
    await t.enterText(find.widgetWithText(TextField, 'Cree su clave'), 'corta');
    await tocar(t, find.text('Entrar'));
    expect(find.text('La clave debe tener al menos 8 caracteres.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Cree su clave'), 'clave-larga');
    await tocar(t, find.text('Entrar'));
    expect(find.text('ZZA 001'), findsOneWidget);
    expect(s.pedidos.single.$1, '/v1/auth/codigo');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('cabe en un celular pequeño con la letra grande', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() { t.view.reset(); t.platformDispatcher.clearTextScaleFactorTestValue(); });
    await entrar(t);
    await t.tap(find.text('ZZA 001'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tocar(t, find.byType(BackButton));
    await tocar(t, find.byTooltip('Ajustes'));
    await tocar(t, find.text('Taxis'));
    await tocar(t, find.text('ZZA 001'));
    expect(t.takeException(), isNull);
    await tocar(t, find.byType(BackButton));
    await tocar(t, find.text('Agregar taxi'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('elige el carro de la lista y quedan puestas la marca y la línea (CAM-08)', (t) async {
    s.rol = 'dueno';
    s.filas = {..._filas, 'modelos': [
      {'id': 'm1', 'marca': 'Hyundai', 'linea': 'Accent', 'como_taxi': 'Súper Pony'},
      {'id': 'm2', 'marca': 'Kia', 'linea': 'Picanto', 'como_taxi': 'Eko Taxi', 'motor': '1.0 L', 'desde': 2011, 'hasta': 2018},
    ]};
    final n = celular.encender(s.api);
    await t.runAsync(() => n.entrar('x', 'x'));
    await t.runAsync(n.sincronizar);
    await t.pumpWidget(MaterialApp(home: DatosTaxi(n, id: 'v')));
    await t.tap(find.text('Buscar el carro en la lista'));
    await t.pumpAndSettle();
    expect(find.text('Eko Taxi · 1.0 L · 2011 a 2018'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'super pony');
    await t.pumpAndSettle();
    expect(find.text('Kia Picanto'), findsNothing);
    await t.tap(find.text('Hyundai Accent'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Hyundai'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Accent'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(n.salir);
  });

  testWidgets('cobra, rebaja y anula desde la cuenta del conductor (RF-12)', (t) async {
    s.rol = 'dueno';
    s.filas = {..._filas, 'turnos': [{'id': 'tu', 'vehiculo_id': 'v', 'conductor_id': 'con', 'franja': 'completo', 'cuota_cop': 90000, 'por_revisar': false,
      'km_inicio': 1, 'fecha_jornada': '2026-12-01', 'abierto_en': '2026-12-01T12:00:00Z', 'cerrado_en': '2026-12-01T22:00:00Z', 'estado': 'cerrado'}]};
    final n = celular.encender(s.api);
    await t.runAsync(() => n.entrar('x', 'x'));
    await t.runAsync(n.sincronizar);
    s.senal = false;
    await t.pumpWidget(MaterialApp(home: Cuenta(n, 'con')));
    Future<void> mover(String tipo, String valor, String porque) async {
      await t.pumpAndSettle();
      await t.tap(find.text('Cobrar o rebajar'));
      await t.pumpAndSettle();
      if (tipo == 'Rebajar') await t.tap(find.text('Rebajar'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, tipo));
      await t.pumpAndSettle();
      expect(find.text('Escriba el valor.'), findsOneWidget);
      await t.enterText(find.byType(TextField).at(0), valor);
      await t.enterText(find.byType(TextField).at(1), porque);
      await t.tap(find.widgetWithText(FilledButton, tipo));
      await t.pumpAndSettle();
    }
    await mover('Cobrar', '20000', 'Rayón');
    expect(find.text('Debe \$110.000'), findsOneWidget);
    await mover('Rebajar', '30000', 'Se varó');
    expect(find.text('Debe \$80.000'), findsOneWidget);
    expect(n.estado.resumen('v', '2026-12').rebajas, 30000);
    await t.tap(find.text('Cargo: Rayón'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'No fue él');
    await t.pump(); // el botón se prende al escribir el motivo
    await t.tap(find.text('Anular'));
    await t.pumpAndSettle();
    expect(find.text('Debe \$60.000'), findsOneWidget);
    expect(n.cola.map((c) => c.operacion), ['insert', 'insert', 'anular']);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(n.salir);
  });

  test('quién puede anular (RN-13)', () {
    Estado como(String rol, String yo) => Estado({}, [], yo: yo, rol: rol);
    final viejo = {'id': 'm', 'conductor_id': 'con', 'creado_por': 'adm', 'estado': 'confirmado', 'creado_en': '2020-01-01T00:00:00Z'};
    final nuevo = {...viejo, 'creado_en': DateTime.now().toUtc().toIso8601String()};
    expect(como('dueno', 'd').puedeAnular(viejo), isTrue);
    expect(como('dueno', 'd').puedeAnular({...viejo, 'anulado_por': 'd'}), isFalse);
    expect(como('administrador', 'adm').puedeAnular(viejo), isFalse);
    expect(como('administrador', 'adm').puedeAnular(nuevo), isTrue);
    expect(como('administrador', 'otro').puedeAnular(nuevo), isFalse);
    expect(como('conductor', 'con').puedeAnular({...nuevo, 'estado': 'pendiente'}), isFalse);
    expect(como('conductor', 'con').puedeAnular({...nuevo, 'estado': 'pendiente', 'creado_por': 'con'}), isTrue);
  });
}
