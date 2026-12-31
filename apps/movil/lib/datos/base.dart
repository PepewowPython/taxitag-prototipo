import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../dominio/estado.dart';

/// Base local cifrada de un usuario: las filas del servidor tal como llegaron y la cola de envío.
class Base {
  Base(String ruta, String llave) : _db = sqlite3.open(ruta) {
    _db.execute('PRAGMA key = "x\'$llave\'"');
    if (_db.select('PRAGMA cipher_version').isEmpty) throw StateError('La base local no está cifrada');
    _db.execute('''
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS filas (tabla TEXT, id TEXT, datos TEXT NOT NULL, PRIMARY KEY (tabla, id)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS cola (
        n INTEGER PRIMARY KEY AUTOINCREMENT, tabla TEXT NOT NULL, operacion TEXT NOT NULL, id TEXT NOT NULL,
        datos TEXT NOT NULL, grupo TEXT, hecho_en TEXT NOT NULL, estado TEXT NOT NULL DEFAULT 'pendiente', motivo TEXT);
      CREATE TABLE IF NOT EXISTS ajustes (clave TEXT PRIMARY KEY, valor TEXT NOT NULL) WITHOUT ROWID;
    ''');
  }

  final Database _db;
  void cerrar() => _db.close();

  T _juntos<T>(T Function() fn) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final r = fn();
      _db.execute('COMMIT');
      return r;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  int get cursor => int.parse(_db.select("SELECT valor FROM ajustes WHERE clave = 'cursor'").firstOrNull?['valor'] as String? ?? '0');

  Map<String, Map<String, Fila>> filas() {
    final r = <String, Map<String, Fila>>{};
    for (final f in _db.select('SELECT tabla, id, datos FROM filas')) {
      (r[f['tabla'] as String] ??= {})[f['id'] as String] = jsonDecode(f['datos'] as String) as Fila;
    }
    return r;
  }

  List<Cambio> cola() => [
        for (final f in _db.select('SELECT * FROM cola ORDER BY n'))
          Cambio(f['tabla'] as String, f['operacion'] as String, f['id'] as String, jsonDecode(f['datos'] as String) as Fila,
              grupo: f['grupo'] as String?, hechoEn: f['hecho_en'] as String, n: f['n'] as int, estado: f['estado'] as String, motivo: f['motivo'] as String?),
      ];

  void encolar(List<Cambio> cambios) => _juntos(() {
        for (final c in cambios) {
          _db.execute('INSERT INTO cola (tabla, operacion, id, datos, grupo, hecho_en) VALUES (?, ?, ?, ?, ?, ?)',
              [c.tabla, c.operacion, c.id, jsonEncode(c.datos), c.grupo, c.hechoEn]);
        }
      });

  /// Anota la respuesta del servidor. Lo aceptado sigue visible hasta que llegue en la descarga.
  void responder(Map<int, String?> motivos) => _juntos(() {
        for (final MapEntry(key: n, value: motivo) in motivos.entries) {
          _db.execute('UPDATE cola SET estado = ?, motivo = ? WHERE n = ?', [motivo == null ? 'enviado' : 'rechazado', motivo, n]);
        }
      });

  void descartar(int n) => _db.execute("DELETE FROM cola WHERE n = ? AND estado = 'rechazado'", [n]);

  /// Guarda una descarga completa. [desdeCero] reemplaza todo: hay filas que ya no se pueden ver.
  void guardar(Map<String, List<Fila>> cambios, int cursor, {required bool desdeCero}) => _juntos(() {
        if (desdeCero) _db.execute('DELETE FROM filas');
        for (final MapEntry(key: tabla, value: filas) in cambios.entries) {
          for (final f in filas) {
            _db.execute('INSERT OR REPLACE INTO filas VALUES (?, ?, ?)', [tabla, f['id'], jsonEncode(f)]);
          }
        }
        _db.execute("DELETE FROM cola WHERE estado = 'enviado'");
        _db.execute("INSERT OR REPLACE INTO ajustes VALUES ('cursor', ?)", ['$cursor']);
      });
}
