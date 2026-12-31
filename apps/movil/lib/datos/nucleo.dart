import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../dominio/estado.dart';
import 'api.dart';
import 'base.dart';
import 'boveda.dart';

String nuevoId() => const Uuid().v7();
String ahora() => DateTime.now().toUtc().toIso8601String();

/// Lo que toda la app comparte: sesión, base local y sincronización.
class Nucleo extends ChangeNotifier {
  Nucleo({required this.api, required this.boveda, required this.abrirBase});

  final Api api;
  final Boveda boveda;
  final Future<Base> Function(String usuario, String llave) abrirBase;

  Map<String, Object?>? _sesion;
  Base? _base;
  late Estado estado;
  List<Cambio> cola = [];
  bool listo = false, sinSenal = false, sesionVencida = false;
  String? error;
  Future<void>? _enCurso;

  bool get dentro => _base != null;
  bool get sincronizando => _enCurso != null;
  String get yo => (_sesion!['usuario'] as Map)['id'] as String;
  bool get conduce => (estado.fila('usuarios', yo) ?? _sesion!['usuario'] as Map)['conduce'] == true;
  String get empresa => (_sesion!['usuario'] as Map)['empresa'] as String;
  Iterable<Cambio> get rechazados => cola.where((c) => c.estado == 'rechazado');
  int get pendientes => cola.where((c) => c.estado == 'pendiente').length;

  Future<void> iniciar() async {
    final guardada = await boveda.leer('sesion');
    if (guardada != null) await _abrir(jsonDecode(guardada) as Map<String, Object?>);
    listo = true;
    notifyListeners();
    if (dentro) unawaited(sincronizar());
  }

  /// Devuelve las empresas para elegir cuando la persona trabaja en varias.
  Future<List<Map<String, Object?>>?> entrar(String usuario, String clave, {String? empresa}) async {
    final r = await api.pedir('auth/login', cuerpo: {
      'usuario': usuario, 'clave': clave, 'empresa_id': ?empresa, 'dispositivo_id': ?_sesion?['dispositivo_id'],
    });
    if (r['elegir'] case final List l) return l.cast();
    await _guardarSesion(r);
    await _abrir(r);
    sesionVencida = false;
    notifyListeners();
    unawaited(sincronizar());
    return null;
  }

  /// Crea la empresa con quien la registra como dueño, y entra. [id] se conserva entre intentos: así no se crean dos.
  Future<void> crearEmpresa(String id, {required String empresa, required String nombre, required String usuario, required String clave, required bool conduce}) async {
    await api.pedir('auth/empresa', cuerpo: {'id': id, 'empresa': empresa, 'nombre': nombre, 'usuario': usuario, 'clave': clave, 'conduce': conduce});
    await entrar(usuario, clave, empresa: id);
  }

  /// Gasta el código que dio la empresa, con la clave que la persona elige, y entra.
  Future<void> usarCodigo(String usuario, String codigo, String clave) async {
    final r = await api.pedir('auth/codigo', cuerpo: {'usuario': usuario, 'codigo': codigo, 'clave': clave});
    await entrar(usuario, clave, empresa: r['empresa_id'] as String);
  }

  /// Agrega a una persona. Necesita señal: el código lo crea el servidor.
  Future<Map<String, Object?>> invitar(String id, String nombre, String usuario, String rol) async {
    final r = await _conToken((t) => api.pedir('usuarios', token: t, cuerpo: {'id': id, 'nombre': nombre, 'usuario': usuario, 'rol': rol}));
    await _enCurso; // una descarga que ya iba pudo no alcanzar a traerla
    await sincronizar();
    return r;
  }

  Future<Map<String, Object?>> nuevoCodigo(String id) => _conToken((t) => api.pedir('usuarios/$id/codigo', token: t, enviar: true));

  Future<void> salir() async {
    final token = _sesion?['acceso'] as String?;
    await _enCurso;
    // Sin señal igual se sale: el token de renovación se borra aquí.
    unawaited(api.pedir('auth/logout', token: token, enviar: true).then((_) {}, onError: (_) {}));
    await boveda.borrar('sesion');
    _base?.cerrar();
    _base = null;
    _sesion = null;
    notifyListeners();
  }

  Future<void> _guardarSesion(Map<String, Object?> s) => boveda.escribir('sesion', jsonEncode(_sesion = s));

  Future<void> _abrir(Map<String, Object?> s) async {
    _sesion = s;
    _base?.cerrar();
    _base = await abrirBase(yo, await boveda.llaveDeBase(yo));
    _releer();
  }

  void _releer() {
    cola = _base!.cola();
    estado = Estado(_base!.filas(), cola, yo: yo, rol: _sesion!['rol'] as String);
  }

  /// Guarda en el celular y luego intenta enviar. Con varios cambios, entran todos o ninguno.
  void registrar(List<({String tabla, String operacion, String? id, Fila datos})> cambios) {
    final grupo = cambios.length > 1 ? nuevoId() : null, hora = ahora();
    _base!.encolar([for (final c in cambios) Cambio(c.tabla, c.operacion, c.id ?? nuevoId(), c.datos, grupo: grupo, hechoEn: hora)]);
    _releer();
    notifyListeners();
    unawaited(sincronizar());
  }

  void descartar(Cambio c) {
    _base!.descartar(c.n);
    _releer();
    notifyListeners();
  }

  /// Una a la vez. Lo que se registre mientras tanto sale en la siguiente vuelta.
  Future<void> sincronizar() => _enCurso ??= _sincronizar().whenComplete(() {
        _enCurso = null;
        if (dentro) notifyListeners();
      });

  Future<void> _sincronizar() async {
    await Future<void>.delayed(Duration.zero);
    if (!dentro || sesionVencida) return;
    notifyListeners();
    try {
      do {
        await _enviar();
        await _descargar();
      } while (pendientes > 0);
      sinSenal = false;
      error = null;
    } on ErrorApi catch (e) {
      sinSenal = false;
      if (e.estado == 401) sesionVencida = true;
      error = e.estado >= 500 ? 'El servidor falló. Lo pendiente sigue guardado y se vuelve a intentar.' : e.mensaje;
    } catch (e) {
      // Sin red, tiempo agotado o respuesta cortada: todo sigue en la cola.
      sinSenal = true;
      error = null;
    }
  }

  Future<void> _enviar() async {
    while (true) {
      final todos = [for (final c in _base!.cola()) if (c.estado == 'pendiente') c];
      if (todos.isEmpty) return;
      var hasta = todos.length > 400 ? 400 : todos.length;
      // Un grupo no se parte entre dos lotes.
      while (hasta < todos.length && todos[hasta].grupo != null && todos[hasta].grupo == todos[hasta - 1].grupo) {
        hasta++;
      }
      final lote = todos.sublist(0, hasta);
      final r = await _conToken((t) => api.pedir('sync/push', token: t, cuerpo: {
            'lote_id': nuevoId(), 'dispositivo_id': _sesion!['dispositivo_id'], 'enviado_en': ahora(),
            'cambios': [for (final c in lote) c.aJson()],
          }));
      _base!.responder({
        for (final x in (r['resultados'] as List).cast<Map<String, Object?>>())
          lote[x['indice'] as int].n:
              {'aplicado', 'duplicado'}.contains(x['estado']) ? null : x['motivo'] as String? ?? 'El servidor no lo aceptó',
      });
      _releer();
    }
  }

  Future<void> _descargar({bool desdeCero = false}) async {
    var cursor = desdeCero ? 0 : _base!.cursor;
    final completo = cursor == 0, cambios = <String, List<Fila>>{};
    try {
      Map<String, Object?> r;
      do {
        r = await _conToken((t) => api.pedir('sync/pull?cursor=$cursor', token: t));
        for (final MapEntry(:key, :value) in (r['cambios'] as Map<String, Object?>).entries) {
          (cambios[key] ??= []).addAll((value as List).cast<Fila>());
        }
        cursor = r['siguiente_cursor'] as int;
      } while (r['hay_mas'] == true);
    } on ErrorApi catch (e) {
      // Cambió lo que puede ver: se descarga todo de nuevo. La cola no se toca.
      if (e.estado == 410 && !desdeCero) return _descargar(desdeCero: true);
      rethrow;
    }
    _base!.guardar(cambios, cursor, desdeCero: completo);
    _releer();
  }

  Future<Map<String, Object?>> _conToken(Future<Map<String, Object?>> Function(String) fn) async {
    try {
      return await fn(_sesion!['acceso'] as String);
    } on ErrorApi catch (e) {
      if (e.estado != 401) rethrow;
    }
    final r = await api.pedir('auth/refresh', cuerpo: {'refresh_token': _sesion!['refresh_token']});
    await _guardarSesion({..._sesion!, ...r});
    return fn(_sesion!['acceso'] as String);
  }
}
