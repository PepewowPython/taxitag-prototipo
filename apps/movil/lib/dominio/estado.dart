import 'dart:math';

import 'formato.dart';

typedef Fila = Map<String, Object?>;

/// Un cambio de la cola de envío.
class Cambio {
  Cambio(this.tabla, this.operacion, this.id, this.datos, {this.grupo, required this.hechoEn, this.n = 0, this.estado = 'pendiente', this.motivo});

  final int n;
  final String tabla, operacion, id, hechoEn;
  final Fila datos;
  final String? grupo;

  /// pendiente, enviado (el servidor lo aceptó y falta descargarlo) o rechazado
  final String estado;
  final String? motivo;

  Map<String, Object?> aJson() =>
      {'tabla': tabla, 'operacion': operacion, 'id': id, 'datos': datos, 'hecho_en': hechoEn, 'grupo': ?grupo};
}

const categorias = {
  'repuesto': 'Repuesto', 'taller': 'Mantenimiento o arreglo', 'llantas': 'Llantas', 'lavado': 'Lavado', 'parqueadero': 'Parqueadero',
  'combustible': 'Combustible', 'seguro': 'Seguro', 'tramite': 'Trámite o papel', 'administracion': 'Afiliación o administración', 'otro': 'Otro',
};
const papelesTaxi = {
  'soat': 'SOAT', 'tecnomecanica': 'Tecnomecánica', 'tarjeta_operacion': 'Tarjeta de operación',
  'seguro_contractual': 'Seguro contractual', 'seguro_extracontractual': 'Seguro extracontractual',
};

typedef Saldo = ({int saldo, int porConfirmar});
typedef Renglon = ({String fecha, String que, int valor, String estado, String id});

/// Lo que se ve: las filas del servidor con lo pendiente por enviar aplicado encima.
class Estado {
  Estado(Map<String, Map<String, Fila>> servidor, List<Cambio> cola, {required this.yo, required this.rol})
      : _t = {for (final e in servidor.entries) e.key: Map.of(e.value)} {
    for (final c in cola) {
      if (c.estado != 'rechazado') _aplicar(c);
    }
  }

  final String yo, rol;
  final Map<String, Map<String, Fila>> _t;

  Map<String, Map<String, Fila>> get tablas => _t;
  bool get esConductor => rol == 'conductor';
  Map<String, Fila> _tabla(String t) => _t.putIfAbsent(t, () => {});
  Iterable<Fila> filas(String t) => _tabla(t).values;
  Fila? fila(String t, Object? id) => _tabla(t)[id];
  static bool _vale(Fila f) => f['anulado_por'] == null;
  static bool _si(Object? v) => v == true;

  // Copia las reglas del servidor solo para mostrar el resultado mientras no hay señal. Al sincronizar mandan las suyas.
  void _aplicar(Cambio c) {
    final t = _tabla(c.tabla), actual = t[c.id];
    if (c.operacion == 'insert') {
      if (actual != null) return; // ya llegó del servidor
      final f = <String, Object?>{...c.datos, 'id': c.id, 'creado_por': yo};
      if (c.tabla == 'turnos') {
        final fecha = fechaBogota(DateTime.parse(f['abierto_en'] as String));
        f['fecha_jornada'] = fecha;
        f['estado'] = 'abierto';
        if (esConductor || f['cuota_cop'] == null) f['cuota_cop'] = tarifa(f['vehiculo_id'], fecha) ?? 0;
      } else if (c.tabla == 'cierres') {
        final turno = turnoReal(f['turno_id']);
        f['turno_id'] = turno?['id'] ?? f['turno_id'];
        t[c.id] = f;
        _recalcular(turno);
      } else if (c.tabla == 'movimientos') {
        final propio = f['conductor_id'] == yo;
        final tope = (fila('empresas', f['empresa_id']) ?? filas('empresas').firstOrNull)?['tope_rebaja_cop'] as int? ?? 0;
        final excede = f['tipo'] == 'rebaja' && (f['valor_cop'] as int) > tope;
        f['estado'] = rol == 'dueno' || (rol == 'administrador' && !propio && !excede) ? 'confirmado' : 'pendiente';
      } else if (c.tabla == 'gastos') {
        f['estado'] = rol == 'dueno' || (rol == 'administrador' && f['conductor_id'] != yo) ? 'confirmado' : 'pendiente';
        if (f['mantenimiento_id'] != null) f['km'] ??= fila('vehiculos', f['vehiculo_id'])?['km_actual'];
      }
      t[c.id] = f;
      // El tablero solo sube. Al recibir y al liquidar también se lee, y así el mantenimiento por kilómetros avanza.
      final (vehiculo, km) = switch (c.tabla) {
        'lecturas_km' => (f['vehiculo_id'], f['km']),
        'gastos' when f['fecha'] == fechaBogota(DateTime.now()) => (f['vehiculo_id'], f['km']),
        'turnos' => (f['vehiculo_id'], f['km_inicio']),
        'cierres' => (fila('turnos', f['turno_id'])?['vehiculo_id'], f['km_fin']),
        _ => (null, null),
      };
      if ((fila('vehiculos', vehiculo), km) case (final v?, final int km)) {
        _tabla('vehiculos')[v['id'] as String] = {...v, 'km_actual': max(v['km_actual'] as int? ?? 0, km)};
      }
      return;
    }
    if (actual == null) return;
    t[c.id] = {...actual, ...c.datos, if (c.operacion == 'anular') 'anulado_por': yo};
    if (c.operacion == 'anular' && c.tabla == 'turnos') {
      t[c.id]!.addAll({'estado': 'anulado', 'por_revisar': false});
      _liberar();
    }
    if (c.operacion == 'anular' && c.tabla == 'cierres') _recalcular(fila('turnos', actual['turno_id']));
  }

  void _recalcular(Fila? turno) {
    if (turno == null || !{'abierto', 'cerrado'}.contains(turno['estado'])) return;
    final suyos = cierres(turno['id']);
    final c = suyos.where((c) => !_si(c['por_revisar'])).firstOrNull ?? suyos.firstOrNull;
    _tabla('turnos')[turno['id'] as String] = {...turno, 'estado': c == null ? 'abierto' : 'cerrado', 'cerrado_en': c?['cerrado_en']};
    _liberar();
  }

  /// Los turnos apartados que ya no chocan vuelven a contar (RN-16), como en tx.recalcular_turno.
  void _liberar() {
    if (esConductor) return; // no ve los turnos de otros
    final apartados = filas('turnos').where((t) => _si(t['por_revisar'])).toList()
      ..sort((a, b) => (a['abierto_en'] as String).compareTo(b['abierto_en'] as String));
    for (final t in apartados) {
      if (cruzados(t).isEmpty) _tabla('turnos')[t['id'] as String] = {...t, 'por_revisar': false};
    }
  }

  /// Los cierres sin anular de un turno.
  List<Fila> cierres(Object? turno) => filas('cierres').where((c) => c['turno_id'] == turno && _vale(c)).toList();

  /// Los turnos que cuentan y chocan con este: mismo taxi o misma persona, más de 30 minutos (tx.choca).
  List<Fila> cruzados(Fila t) {
    DateTime hora(Fila f) => DateTime.parse(f['abierto_en'] as String);
    bool empiezaAntes(Fila a, Fila b) =>
        b['cerrado_en'] == null || hora(a).isBefore(DateTime.parse(b['cerrado_en'] as String).subtract(const Duration(minutes: 30)));
    return filas('turnos')
        .where((o) =>
            o['id'] != t['id'] && {'abierto', 'cerrado'}.contains(o['estado']) && !_si(o['por_revisar']) &&
            (o['vehiculo_id'] == t['vehiculo_id'] || o['conductor_id'] == t['conductor_id']) && empiezaAntes(o, t) && empiezaAntes(t, o))
        .toList()
      ..sort((a, b) => hora(a).compareTo(hora(b)));
  }

  Fila? turnoReal(Object? id) {
    final t = fila('turnos', id);
    return t?['duplicado_de'] == null ? t : fila('turnos', t!['duplicado_de']) ?? t;
  }

  /// La tarifa vigente ese día (tx.cuota_de). Nula si el taxi no tiene.
  int? tarifa(Object? vehiculo, String fecha, {String franja = 'completo'}) {
    final t = tarifaVigente(vehiculo, fecha, franja: franja);
    final domingo = DateTime.parse('${fecha}T00:00:00Z').weekday == DateTime.sunday;
    if (t == null) return null;
    return (domingo ? t['cuota_domingo_cop'] : null) as int? ?? t['cuota_cop'] as int;
  }

  /// Las cuotas que ya se anotaron para empezar después de [fecha].
  List<Fila> tarifasDesde(Object? vehiculo, String fecha) =>
      filas('tarifas').where((t) => t['vehiculo_id'] == vehiculo && _vale(t) && (t['desde'] as String).compareTo(fecha) > 0).toList()
        ..sort((a, b) => (a['desde'] as String).compareTo(b['desde'] as String));

  Fila? tarifaVigente(Object? vehiculo, String fecha, {String franja = 'completo'}) {
    final vigentes = filas('tarifas')
        .where((t) => t['vehiculo_id'] == vehiculo && (t['franja'] ?? 'completo') == franja && _vale(t) && (t['desde'] as String).compareTo(fecha) <= 0)
        .toList()
      ..sort((a, b) {
        final d = (b['desde'] as String).compareTo(a['desde'] as String);
        // Lo que falta por enviar no trae creado_en: es lo último que se escribió aquí.
        if (d != 0) return d;
        final e = (b['creado_en'] as String? ?? '~').compareTo(a['creado_en'] as String? ?? '~');
        return e != 0 ? e : (b['id'] as String).compareTo(a['id'] as String);
      });
    return vigentes.firstOrNull;
  }

  /// La cuota con los días especiales, que solo la bajan (RN-11).
  int cuotaEfectiva(Fila turno) => filas('dias_especiales')
      .where((d) => d['vehiculo_id'] == turno['vehiculo_id'] && d['fecha'] == turno['fecha_jornada'] && _vale(d))
      .fold(turno['cuota_cop'] as int, (m, d) => min(m, d['cuota_cop'] as int));

  /// Cuenta del conductor, lo más nuevo primero. Positivo: debe. Igual a la vista tx.cuenta_conductor.
  List<Renglon> cuenta(String conductor) => [
        for (final t in filas('turnos'))
          if (t['conductor_id'] == conductor && t['estado'] == 'cerrado' && !_si(t['por_revisar']))
            (fecha: t['fecha_jornada'] as String, que: 'Cuota ${placa(t['vehiculo_id'])}', valor: cuotaEfectiva(t), estado: 'confirmado', id: t['id'] as String),
        for (final m in filas('movimientos'))
          if (m['conductor_id'] == conductor && _vale(m) && m['estado'] != 'rechazado')
            (
              fecha: fechaBogota(DateTime.parse(m['hecho_en'] as String)),
              que: switch (m['tipo']) { 'entrega' => 'Entrega', 'cargo' => 'Cargo: ${m['concepto']}', _ => 'Rebaja: ${m['concepto']}' },
              valor: (m['tipo'] == 'cargo' ? 1 : -1) * (m['valor_cop'] as int),
              estado: m['estado'] as String,
              id: m['id'] as String,
            ),
        for (final g in filas('gastos'))
          if (g['conductor_id'] == conductor && _vale(g) && g['estado'] != 'rechazado')
            (fecha: g['fecha'] as String, que: 'Gasto: ${queGasto(g)}', valor: -(g['valor_cop'] as int), estado: g['estado'] as String, id: g['id'] as String),
      ]..sort((a, b) => b.fecha.compareTo(a.fecha));

  /// Si esta persona puede anular un dinero o un gasto (RN-13), como en tx.decidir.
  bool puedeAnular(Fila f) {
    if (!_vale(f)) return false;
    final mio = f['creado_por'] == yo, pendiente = f['estado'] == 'pendiente';
    if (rol == 'dueno') return true;
    if (esConductor) return mio && pendiente && f['conductor_id'] == yo;
    // Lo que falta por enviar no trae creado_en: se acaba de hacer.
    final hecho = DateTime.tryParse(f['creado_en'] as String? ?? '');
    return pendiente || mio && (hecho == null || DateTime.now().difference(hecho).inHours < 24);
  }

  Saldo saldo(String conductor) {
    var confirmado = 0, pendiente = 0;
    for (final r in cuenta(conductor)) {
      r.estado == 'confirmado' ? confirmado += r.valor : pendiente += r.valor;
    }
    return (saldo: confirmado, porConfirmar: pendiente);
  }

  String placa(Object? vehiculo) => placaBonita(fila('vehiculos', vehiculo)?['placa'] as String? ?? 'otro taxi');
  String nombre(Object? usuario) => fila('usuarios', usuario)?['nombre'] as String? ?? 'Sin nombre';

  /// Los activos, y el que se desactivó mientras otro celular lo entregaba.
  List<Fila> get taxis => filas('vehiculos').where((v) => v['activo'] != false || turnoAbierto(vehiculo: v['id']) != null).toList()
    ..sort((a, b) => (a['placa'] as String).compareTo(b['placa'] as String));

  List<Fila> get conductores => filas('usuarios').where((u) => _si(u['conduce']) || u['rol'] == 'conductor').toList()
    ..sort((a, b) => (a['nombre'] as String).compareTo(b['nombre'] as String));

  Fila? turnoAbierto({Object? vehiculo, Object? conductor}) => filas('turnos')
      .where((t) =>
          t['estado'] == 'abierto' && !_si(t['por_revisar']) &&
          (vehiculo == null || t['vehiculo_id'] == vehiculo) && (conductor == null || t['conductor_id'] == conductor))
      .firstOrNull;

  /// El turno que tiene alguien ahora, aunque esté apartado por un cruce.
  Fila? turnoDe(Object? conductor) =>
      turnoAbierto(conductor: conductor) ?? filas('turnos').where((t) => t['estado'] == 'abierto' && t['conductor_id'] == conductor).firstOrNull;

  /// Quién puede tomar un taxi: los habilitados y los dueños que conducen.
  List<Fila> habilitados(Object? vehiculo) => [
        for (final u in conductores)
          if (u['activo'] != false && ((u['rol'] == 'dueno') || puedeTomar(vehiculo, u['id']))) u,
      ];

  bool puedeTomar(Object? vehiculo, Object? conductor) =>
      filas('habilitaciones').any((h) => h['vehiculo_id'] == vehiculo && h['conductor_id'] == conductor && h['hasta'] == null);

  /// El último que tuvo el taxi, para proponerlo.
  Object? conductorHabitual(Object? vehiculo) {
    final t = filas('turnos').where((t) => t['vehiculo_id'] == vehiculo && t['estado'] == 'cerrado').toList()
      ..sort((a, b) => (b['abierto_en'] as String).compareTo(a['abierto_en'] as String));
    return t.firstOrNull?['conductor_id'];
  }

  /// Lo que esta persona puede confirmar. Nadie confirma lo propio, salvo el dueño (RN-08).
  List<Fila> get porConfirmar => esConductor
      ? []
      : (filas('movimientos').where((m) => m['estado'] == 'pendiente' && _vale(m) && (rol == 'dueno' || (m['conductor_id'] != yo && m['tipo'] != 'rebaja'))).toList()
        ..sort((a, b) => (a['hecho_en'] as String).compareTo(b['hecho_en'] as String)));

  /// Otra entrega igual del mismo día: quizá es el mismo efectivo anotado dos veces (RN-10).
  bool parecida(Fila m) => m['tipo'] == 'entrega' && filas('movimientos').any((o) =>
      o['id'] != m['id'] && _vale(o) && o['estado'] != 'rechazado' && o['tipo'] == 'entrega' &&
      o['conductor_id'] == m['conductor_id'] && o['valor_cop'] == m['valor_cop'] &&
      fechaBogota(DateTime.parse(o['hecho_en'] as String)) == fechaBogota(DateTime.parse(m['hecho_en'] as String)));

  /// Gastos que alguien pagó y faltan por aprobar.
  List<Fila> get gastosPorAprobar => esConductor
      ? []
      : (filas('gastos').where((g) => g['estado'] == 'pendiente' && _vale(g) && (rol == 'dueno' || g['conductor_id'] != yo)).toList()
        ..sort((a, b) => (a['fecha'] as String).compareTo(b['fecha'] as String)));

  /// Qué se hizo o se compró.
  String queGasto(Fila g) =>
      fila('mantenimientos', g['mantenimiento_id'])?['nombre'] as String? ?? g['descripcion'] as String? ?? categorias[g['categoria']] ?? 'Otro';

  // ---------------------------------------------------------------- Metas y cuaderno

  /// El día que está trabajando: el del turno abierto, aunque ya pasó la medianoche.
  String jornada(String conductor) => turnoDe(conductor)?['fecha_jornada'] as String? ?? fechaBogota(DateTime.now());

  /// La meta vigente ese día. Nula si no tiene, o si no la comparte con quien mira.
  Fila? meta(String conductor, String fecha) {
    final l = filas('metas')
        .where((m) => m['conductor_id'] == conductor && (_si(m['solo_dia']) ? m['desde'] == fecha : (m['desde'] as String).compareTo(fecha) <= 0))
        .toList()
      ..sort((a, b) {
        final d = (b['desde'] as String).compareTo(a['desde'] as String);
        if (d != 0) return d;
        final e = (b['creado_en'] as String? ?? '~').compareTo(a['creado_en'] as String? ?? '~');
        return e != 0 ? e : (b['id'] as String).compareTo(a['id'] as String);
      });
    return l.firstOrNull?['meta_cop'] == 0 ? null : l.firstOrNull;
  }

  List<Fila> cuaderno(String fecha) => filas('cuaderno').where((c) => c['conductor_id'] == yo && c['fecha'] == fecha && _vale(c)).toList()
    ..sort((a, b) => (b['id'] as String).compareTo(a['id'] as String));

  /// Las cuentas de un día para el conductor: libre = recogido − gastado − cuota.
  ({int recogido, int gastado, int cuota, int libre}) dia(String fecha) {
    var recogido = 0, gastado = 0;
    for (final c in cuaderno(fecha)) {
      c['tipo'] == 'ingreso' ? recogido += c['valor_cop'] as int : gastado += c['valor_cop'] as int;
    }
    final cuota = filas('turnos')
        .where((t) => t['conductor_id'] == yo && t['fecha_jornada'] == fecha && {'abierto', 'cerrado'}.contains(t['estado']))
        .fold(0, (s, t) => s + cuotaEfectiva(t));
    return (recogido: recogido, gastado: gastado, cuota: cuota, libre: recogido - gastado - cuota);
  }

  // ---------------------------------------------------------------- Taxis

  /// Lo que dejó un taxi en un mes («2026-12»): lo causado menos rebajas y gastos aprobados. Igual a tx.resumen_taxis.
  ({int cuotas, int rebajas, int gastos, int deja}) resumen(Object? vehiculo, String mes) {
    bool delMes(Object? f) => (f as String).startsWith(mes);
    final turnos = {for (final t in filas('turnos')) if (t['vehiculo_id'] == vehiculo && delMes(t['fecha_jornada'])) t['id']: t};
    var cuotas = 0, rebajas = 0, gastos = 0;
    for (final t in turnos.values) {
      if (t['estado'] != 'cerrado' || _si(t['por_revisar'])) continue;
      final c = cierres(t['id']).where((c) => !_si(c['por_revisar'])).firstOrNull;
      cuotas += cuotaEfectiva(t) + (c?['producido_cop'] as int? ?? 0);
    }
    for (final m in filas('movimientos')) {
      if (m['tipo'] == 'rebaja' && m['estado'] == 'confirmado' && _vale(m) && turnos.containsKey(m['turno_id'])) rebajas += m['valor_cop'] as int;
    }
    for (final g in filas('gastos')) {
      if (g['vehiculo_id'] == vehiculo && g['estado'] == 'confirmado' && _vale(g) && delMes(g['fecha'])) gastos += g['valor_cop'] as int;
    }
    return (cuotas: cuotas, rebajas: rebajas, gastos: gastos, deja: cuotas - rebajas - gastos);
  }

  List<Fila> gastosDe(Object? vehiculo) => filas('gastos').where((g) => g['vehiculo_id'] == vehiculo && _vale(g) && g['estado'] != 'rechazado').toList()
    ..sort((a, b) {
      final d = (b['fecha'] as String).compareTo(a['fecha'] as String);
      return d != 0 ? d : (b['id'] as String).compareTo(a['id'] as String);
    });

  List<Fila> mantenimientos(Object? vehiculo) => filas('mantenimientos').where((m) => m['vehiculo_id'] == vehiculo && m['activo'] != false).toList()
    ..sort((a, b) => (a['nombre'] as String).compareTo(b['nombre'] as String));

  /// Cuándo toca, contado desde el último gasto válido (RN-21). [nivel]: 2 vencido, 1 pronto, 0 al día.
  ({int nivel, String texto}) cuandoToca(Fila m) {
    final ultimo = gastosDe(m['vehiculo_id']).where((g) => g['mantenimiento_id'] == m['id']).firstOrNull;
    final km = fila('vehiculos', m['vehiculo_id'])?['km_actual'] as int? ?? 0;
    var nivel = 0;
    final partes = <String>[];
    if (m['cada_km'] case final int cada) {
      // Sin kilometraje anotado se cuenta desde hoy, en lugar de romper la ficha.
      final resta = ((ultimo?['km'] ?? m['ultimo_km']) as int? ?? km) + cada - km;
      nivel = resta <= 0 ? 2 : resta <= 500 ? 1 : 0;
      partes.add(resta < 0 ? 'pasado por ${pesos(-resta).substring(1)} km' : resta == 0 ? 'toca ya' : 'en ${pesos(resta).substring(1)} km');
    }
    if (m['cada_meses'] case final int cada) {
      final d = DateTime.parse((ultimo?['fecha'] ?? m['ultima_fecha']) as String? ?? fechaBogota(DateTime.now()));
      final fin = DateTime(d.year, d.month + cada + 1, 0).day, vence = DateTime(d.year, d.month + cada, min(d.day, fin));
      final f = vence.toIso8601String().substring(0, 10), dias = diasHasta(f);
      nivel = max(nivel, dias <= 0 ? 2 : dias <= 15 ? 1 : 0);
      partes.add(dias < 0 ? 'venció el ${fechaLarga(f)}' : 'el ${fechaLarga(f)}');
    }
    return (nivel: nivel, texto: 'Toca ${partes.join(' o ')}'.replaceFirst('Toca toca', 'Toca').replaceFirst('Toca pasado', 'Pasado').replaceFirst('Toca venció', 'Venció'));
  }

  /// El papel que cuenta de cada tipo: el que vence más tarde (RN-31).
  Fila? papel(Object? vehiculo, String tipo) => (filas('papeles').where((p) => p['vehiculo_id'] == vehiculo && p['tipo'] == tipo && _vale(p)).toList()
        ..sort((a, b) => (b['vence'] as String).compareTo(a['vence'] as String)))
      .firstOrNull;

  int nivelPapel(Fila p) => switch (diasHasta(p['vence'] as String)) { < 0 => 2, <= 30 => 1, _ => 0 };

  List<Fila> fallas(Object? vehiculo) => filas('novedades').where((f) => f['vehiculo_id'] == vehiculo && f['hasta'] == null).toList()
    ..sort((a, b) => (a['desde'] as String).compareTo(b['desde'] as String));

  /// Lo que necesita un taxi, en una frase por asunto. Primero lo más grave.
  List<({int nivel, String texto})> asuntos(Object? vehiculo) => [
        for (final f in fallas(vehiculo)) (nivel: _si(f['parado']) ? 3 : 2, texto: '${_si(f['parado']) ? 'Parado: ' : 'Falla: '}${f['descripcion']}'),
        for (final tipo in papelesTaxi.entries)
          if (papel(vehiculo, tipo.key) case final p? when nivelPapel(p) > 0)
            (nivel: nivelPapel(p), texto: '${tipo.value}: ${textoVence(p['vence'] as String)}'),
        if (!esConductor) // el conductor no ve los gastos de los demás y saldría mal
          for (final m in mantenimientos(vehiculo))
            if (cuandoToca(m) case final c when c.nivel > 0) (nivel: c.nivel, texto: '${m['nombre']}: ${c.texto.toLowerCase()}'),
      ]..sort((a, b) => b.nivel.compareTo(a.nivel));

  /// El catálogo de modelos de taxi (CAM-08), por marca y línea.
  List<Fila> get modelos => filas('modelos').toList()..sort((a, b) => nombreModelo(a).compareTo(nombreModelo(b)));
  static String nombreModelo(Fila m) => [m['marca'], m['linea'], if (m['como_taxi'] != null) '(${m['como_taxi']})'].join(' ');

  /// Los talleres ya usados, para no escribirlos otra vez.
  List<String> get talleres => {for (final g in filas('gastos')) if (g['taller'] case final String t when t.isNotEmpty) t}.toList()..sort();

  /// Turnos que el servidor dejó por revisar, y abiertos hace más de 24 horas (RN-04).
  List<Fila> get turnosPorAtender => filas('turnos')
      .where((t) =>
          {'abierto', 'cerrado'}.contains(t['estado']) &&
          (_si(t['por_revisar']) ||
              t['estado'] == 'abierto' && DateTime.now().difference(DateTime.parse(t['abierto_en'] as String)).inHours >= 24))
      .toList();
}
