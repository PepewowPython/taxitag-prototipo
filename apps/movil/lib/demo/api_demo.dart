import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../datos/api.dart';
import '../dominio/estado.dart';
import 'datos_demo.dart';

/// Hace de servidor dentro del celular, para la demostración (CAM-10). Usa las reglas de [Estado], que son copia de las del servidor,
/// y entrega a cada persona lo mismo que le entregaría el de verdad. No separa empresas ni revisa claves: no es para datos reales.
class ApiDemo extends Api {
  ApiDemo({this.carpeta}) : super('demo:');

  /// Donde guarda sus datos. En la app, la carpeta privada de la app.
  final Directory? carpeta;
  bool senal = true;

  Map<String, Map<String, Fila>>? _filas;
  int _seq = 0;

  /// Desde qué punto cada persona tiene que descargar todo otra vez, porque cambió lo que puede ver.
  Map<String, int> _corte = {};

  Future<Directory> get _carpeta async => carpeta ?? await getApplicationSupportDirectory();
  Future<File> get _archivo async => File('${(await _carpeta).path}/demo.json');

  Future<void> _abrir() async {
    if (_filas != null) return;
    final f = await _archivo;
    if (await f.exists()) {
      final d = jsonDecode(await f.readAsString()) as Map<String, Object?>;
      _seq = d['seq'] as int;
      _corte = (d['corte'] as Map).cast();
      _filas = {
        for (final MapEntry(:key, :value) in (d['filas'] as Map<String, Object?>).entries) key: (value as Map<String, Object?>).cast<String, Fila>(),
      };
      return;
    }
    final datos = {...datosDemo(DateTime.now()), 'modelos': (jsonDecode(await rootBundle.loadString('assets/demo/modelos.json')) as List).cast<Fila>()};
    _filas = {for (final t in datos.entries) t.key: {for (final f in t.value) f['id'] as String: {...f, 'seq': ++_seq}}};
    await _guardar();
  }

  Future<void> _guardar() async {
    final f = await _archivo, nuevo = File('${f.path}.nuevo');
    // Con otro nombre y luego en su lugar: si se apaga a la mitad, queda el anterior completo.
    await nuevo.writeAsString(jsonEncode({'seq': _seq, 'corte': _corte, 'filas': _filas}), flush: true);
    await nuevo.rename(f.path);
  }

  /// Vuelve a los datos del principio. Las bases de cada persona se borran con la app fuera de sesión.
  Future<void> reiniciar() async {
    _filas = null;
    _seq = 0;
    _corte = {};
    senal = true;
    for (final f in (await _carpeta).listSync().whereType<File>()) {
      final nombre = f.uri.pathSegments.last;
      if (nombre == 'demo.json' || nombre.contains('.db')) f.deleteSync();
    }
  }

  @override
  Future<Map<String, Object?>> pedir(String ruta, {Map<String, Object?>? cuerpo, String? token, bool enviar = false}) async {
    // Elegir una persona funciona siempre: no es un ingreso de verdad.
    if (!senal && !ruta.startsWith('auth/')) throw const SocketException('sin señal, simulado');
    await _abrir();
    if (ruta == 'auth/login') {
      final u = _filas!['usuarios']![cuerpo!['usuario']]!;
      return {
        'acceso': u['id'], 'refresh_token': '', 'rol': u['rol'], 'dispositivo_id': 'demo',
        'usuario': {'id': u['id'], 'empresa': _filas!['empresas']!.values.first['nombre'], 'conduce': u['conduce']},
      };
    }
    if (ruta == 'auth/logout') return {};
    final yo = _filas!['usuarios']![token];
    if (yo == null) throw ErrorApi(401, 'Elija una persona');
    if (ruta == 'sync/push') return _recibir(yo, (cuerpo!['cambios'] as List).cast());
    if (ruta.startsWith('sync/pull')) return _entregar(yo, int.parse(ruta.split('cursor=').last));
    if (ruta == 'usuarios') {
      final c = cuerpo!;
      _poner('usuarios', {'id': c['id'], 'nombre': c['nombre'], 'rol': c['rol'], 'conduce': c['rol'] == 'conductor', 'activo': true, 'comparte_metas': false, 'pendiente': true});
      await _guardar();
      return {'codigo': _codigo(), 'usuario': c['usuario']};
    }
    if (ruta.startsWith('usuarios/')) return {'codigo': _codigo(), 'usuario': 'su celular'};
    throw ErrorApi(404, 'La demostración no tiene esta función');
  }

  static String _codigo() {
    const letras = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = Random();
    String parte() => [for (var i = 0; i < 4; i++) letras[r.nextInt(letras.length)]].join();
    return '${parte()}-${parte()}';
  }

  void _poner(String tabla, Fila f) => (_filas![tabla] ??= {})[f['id'] as String] = {...f, 'seq': ++_seq};

  Future<Map<String, Object?>> _recibir(Fila yo, List<Map<String, Object?>> cambios) async {
    final resultados = <Map<String, Object?>>[];
    for (final (i, c) in cambios.indexed) {
      final tabla = c['tabla'] as String, id = c['id'] as String;
      if (c['operacion'] == 'insert' && _filas![tabla]?[id] != null) {
        resultados.add({'indice': i, 'estado': 'duplicado'});
        continue;
      }
      final e = Estado(_filas!, [Cambio(tabla, c['operacion'] as String, id, c['datos'] as Fila, hechoEn: c['hecho_en'] as String)],
          yo: yo['id'] as String, rol: yo['rol'] as String);
      for (final MapEntry(key: t, value: filas) in e.tablas.entries) {
        for (final f in filas.values.toList()) {
          final antes = _filas![t]?[f['id']];
          if (identical(antes, f)) continue;
          _poner(t, {...f, 'creado_en': antes?['creado_en'] ?? c['hecho_en']});
          if (t == 'habilitaciones') _corte[f['conductor_id'] as String] = _seq;
          if (t == 'usuarios' && antes?['comparte_metas'] != f['comparte_metas']) {
            for (final d in _filas!['usuarios']!.values.where((u) => u['rol'] == 'dueno')) {
              _corte[d['id'] as String] = _seq;
            }
          }
        }
      }
      resultados.add({'indice': i, 'estado': 'aplicado'});
    }
    await _guardar();
    return {'resultados': resultados};
  }

  /// Lo que puede ver cada quien, igual que en tx.sync_pull.
  Map<String, Object?> _entregar(Fila yo, int cursor) {
    final id = yo['id'] as String, rol = yo['rol'], conductor = rol == 'conductor', t = _filas!;
    if (cursor > 0 && cursor < (_corte[id] ?? 0)) throw ErrorApi(410, 'Cambió lo que puede ver');
    final mios = {
      for (final h in t['habilitaciones']?.values ?? const <Fila>[]) if (h['conductor_id'] == id && h['hasta'] == null) h['vehiculo_id'],
      for (final x in t['turnos']?.values ?? const <Fila>[]) if (x['conductor_id'] == id) x['vehiculo_id'],
    };
    bool ve(String tabla, Fila f) => switch (tabla) {
          'cuaderno' => f['conductor_id'] == id,
          'metas' => f['conductor_id'] == id || rol == 'dueno' && t['usuarios']![f['conductor_id']]?['comparte_metas'] == true,
          _ when !conductor => true,
          'usuarios' => f['id'] == id || f['rol'] != 'conductor',
          'vehiculos' => mios.contains(f['id']),
          'tarifas' || 'dias_especiales' || 'mantenimientos' || 'papeles' || 'novedades' => mios.contains(f['vehiculo_id']),
          'habilitaciones' || 'turnos' || 'movimientos' || 'gastos' => f['conductor_id'] == id,
          'cierres' => t['turnos']?[f['turno_id']]?['conductor_id'] == id,
          'lecturas_km' => false,
          _ => true,
        };
    return {
      'cambios': {
        for (final MapEntry(key: tabla, value: filas) in t.entries)
          if ([for (final f in filas.values) if (f['seq'] as int > cursor && ve(tabla, f)) f] case final l when l.isNotEmpty) tabla: l,
      },
      'siguiente_cursor': _seq,
      'hay_mas': false,
    };
  }
}
