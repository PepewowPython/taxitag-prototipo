import 'dart:io';

import 'package:taxitag/datos/api.dart';
import 'package:taxitag/datos/base.dart';
import 'package:taxitag/datos/boveda.dart';
import 'package:taxitag/datos/nucleo.dart';

class BovedaDePrueba implements Boveda {
  final m = <String, String>{};
  @override
  Future<String?> leer(String clave) async => m[clave];
  @override
  Future<void> escribir(String clave, String valor) async => m[clave] = valor;
  @override
  Future<void> borrar(String clave) async => m.remove(clave);
}

/// Un celular: su carpeta y su bóveda sobreviven a cerrar la app.
class Celular {
  final carpeta = Directory.systemTemp.createTempSync('taxitag_prueba_');
  final boveda = BovedaDePrueba();
  Nucleo encender(Api api) => Nucleo(api: api, boveda: boveda, abrirBase: (u, llave) async => Base('${carpeta.path}/$u.db', llave));
  void botar() => carpeta.deleteSync(recursive: true);
}
