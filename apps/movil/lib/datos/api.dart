import 'dart:convert';

import 'package:http/http.dart' as http;

class ErrorApi implements Exception {
  ErrorApi(this.estado, this.mensaje);
  final int estado;
  final String mensaje;
  @override
  String toString() => mensaje;
}

class Api {
  Api(this.url, [http.Client? cliente]) : _c = cliente ?? http.Client();
  final String url;
  final http.Client _c;

  Future<Map<String, Object?>> pedir(String ruta, {Map<String, Object?>? cuerpo, String? token, bool enviar = false}) async {
    final uri = Uri.parse('$url/v1/$ruta');
    final cabeceras = {if (cuerpo != null) 'content-type': 'application/json', if (token != null) 'authorization': 'Bearer $token'};
    final r = await (cuerpo != null || enviar
            ? _c.post(uri, headers: cabeceras, body: cuerpo == null ? null : jsonEncode(cuerpo))
            : _c.get(uri, headers: cabeceras))
        .timeout(const Duration(seconds: 30));
    final datos = r.bodyBytes.isEmpty ? <String, Object?>{} : jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, Object?>;
    if (r.statusCode >= 400) throw ErrorApi(r.statusCode, '${datos['message'] ?? 'Error ${r.statusCode}'}');
    return datos;
  }
}
