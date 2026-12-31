import '../dominio/estado.dart';
import '../dominio/formato.dart';

/// Las personas con las que se puede entrar.
const personasDemo = [
  (id: 'dueno', nombre: 'Rosa Duarte', rol: 'dueno', papel: 'Dueña', ve: 'Cuánto deja cada taxi, quién debe y qué se vence'),
  (id: 'admin', nombre: 'Tomás Rey', rol: 'administrador', papel: 'Administrador', ve: 'Entrega los taxis y recibe el dinero'),
  (id: 'marta', nombre: 'Marta Quintero', rol: 'conductor', papel: 'Conductora', ve: 'Su turno, su cuenta y su meta del día'),
];

/// Una empresa inventada, con fechas contadas desde [hoy] para que siempre parezca reciente. Ninguna persona ni placa es real.
Map<String, List<Fila>> datosDemo(DateTime hoy) {
  String hace(num horas) => hoy.toUtc().subtract(Duration(minutes: (horas * 60).round())).toIso8601String();
  String dia(int d) => fechaBogota(hoy.subtract(Duration(days: d)));
  const taxis = [('t1', 'ZZA104', 'Kia', 'Picanto', 2022, 152140), ('t2', 'ZZA218', 'Hyundai', 'Grand i10', 2021, 187320), ('t3', 'ZZA367', 'Renault', 'Logan', 2023, 96480), ('t4', 'ZZA452', 'Hyundai', 'Atos', 2011, 398700)];
  const conductores = [('marta', 'Marta Quintero'), ('julian', 'Julián Ossa'), ('diana', 'Diana Restrepo'), ('wilson', 'Wilson Cano')];
  final r = {
    'empresas': <Fila>[{'id': 'e', 'nombre': 'Taxis El Faro', 'tope_rebaja_cop': 20000}],
    'usuarios': <Fila>[
      {'id': 'dueno', 'nombre': 'Rosa Duarte', 'rol': 'dueno', 'conduce': false, 'activo': true, 'comparte_metas': false},
      {'id': 'admin', 'nombre': 'Tomás Rey', 'rol': 'administrador', 'conduce': false, 'activo': true, 'comparte_metas': false},
      for (final (id, nombre) in conductores) {'id': id, 'nombre': nombre, 'rol': 'conductor', 'conduce': true, 'activo': true, 'comparte_metas': id == 'julian'},
    ],
    'vehiculos': <Fila>[
      for (final (i, (id, placa, marca, linea, anio, km)) in taxis.indexed)
        {'id': id, 'placa': placa, 'marca': marca, 'linea': linea, 'anio': anio, 'numero_interno': '${101 + i}', 'km_actual': km, 'activo': true},
    ],
    'habilitaciones': <Fila>[
      for (final (v, _, _, _, _, _) in taxis) for (final (c, _) in conductores) {'id': 'h-$v-$c', 'vehiculo_id': v, 'conductor_id': c, 'desde': hace(24 * 60), 'hasta': null},
    ],
    'tarifas': <Fila>[
      for (final (v, _, _, _, _, _) in taxis) {'id': 'c-$v', 'vehiculo_id': v, 'franja': 'completo', 'desde': dia(60), 'cuota_cop': v == 't4' ? 70000 : 90000, 'cuota_domingo_cop': 60000},
    ],
    'turnos': <Fila>[], 'cierres': <Fila>[], 'movimientos': <Fila>[], 'gastos': <Fila>[],
    'mantenimientos': <Fila>[
      {'id': 'm1', 'vehiculo_id': 't1', 'nombre': 'Cambio de aceite y filtro', 'cada_km': 5000, 'ultimo_km': 147500, 'ultima_fecha': dia(27), 'activo': true},
      {'id': 'm2', 'vehiculo_id': 't1', 'nombre': 'Rotación y alineación de llantas', 'cada_km': 10000, 'ultimo_km': 146000, 'ultima_fecha': dia(35), 'activo': true},
      {'id': 'm3', 'vehiculo_id': 't2', 'nombre': 'Cambio de aceite y filtro', 'cada_km': 5000, 'ultimo_km': 182000, 'ultima_fecha': dia(33), 'activo': true},
    ],
    'papeles': <Fila>[
      for (final (i, (v, _, _, _, _, _)) in taxis.indexed) ...[
        {'id': 'p-$v-s', 'vehiculo_id': v, 'tipo': 'soat', 'vence': dia(-[210, 12, 95, 140][i])},
        {'id': 'p-$v-t', 'vehiculo_id': v, 'tipo': 'tecnomecanica', 'vence': dia(-[120, 180, 300, 40][i])},
        {'id': 'p-$v-o', 'vehiculo_id': v, 'tipo': 'tarjeta_operacion', 'vence': dia(-[400, 330, 500, 260][i])},
      ],
    ],
    'novedades': <Fila>[
      {'id': 'n1', 'vehiculo_id': 't4', 'descripcion': 'Se recalienta subiendo', 'parado': true, 'desde': hace(20), 'hasta': null, 'creado_por': 'wilson'},
    ],
    'metas': <Fila>[
      {'id': 'g1', 'conductor_id': 'marta', 'desde': dia(20), 'solo_dia': false, 'meta_cop': 110000},
      {'id': 'g2', 'conductor_id': 'julian', 'desde': dia(20), 'solo_dia': false, 'meta_cop': 120000},
    ],
    'cuaderno': <Fila>[
      {'id': 'q1', 'conductor_id': 'marta', 'fecha': fechaBogota(hoy.subtract(const Duration(hours: 6))), 'tipo': 'ingreso', 'valor_cop': 145000, 'nota': 'Mañana'},
      {'id': 'q2', 'conductor_id': 'marta', 'fecha': fechaBogota(hoy.subtract(const Duration(hours: 6))), 'tipo': 'gasto', 'valor_cop': 40000, 'nota': 'Gasolina'},
    ],
  };
  void turno(String v, String c, int hacia, int km, {int? entrega, String medio = 'efectivo', bool pendiente = false}) {
    final id = 'x-$v-$hacia', abierto = hace(hacia * 24 + 6), fecha = fechaBogota(DateTime.parse(abierto)), cerrado = hacia == 0 ? null : hace(hacia * 24 - 6);
    final domingo = DateTime.parse('${fecha}T00:00:00Z').weekday == DateTime.sunday;
    r['turnos']!.add({
      'id': id, 'vehiculo_id': v, 'conductor_id': c, 'franja': 'completo', 'cuota_cop': domingo ? 60000 : v == 't4' ? 70000 : 90000, 'por_revisar': false,
      'km_inicio': km, 'fecha_jornada': fecha, 'abierto_en': abierto, 'estado': cerrado == null ? 'abierto' : 'cerrado', 'cerrado_en': cerrado,
    });
    if (cerrado == null) return;
    r['cierres']!.add({'id': 'z-$v-$hacia', 'turno_id': id, 'cerrado_en': cerrado, 'km_fin': km + 180, 'por_revisar': false});
    r['movimientos']!.add({
      'id': 'e-$v-$hacia', 'conductor_id': c, 'turno_id': id, 'tipo': 'entrega', 'medio': medio, 'valor_cop': domingo ? min60(entrega) : entrega ?? (v == 't4' ? 70000 : 90000),
      'hecho_en': cerrado, 'estado': pendiente ? 'pendiente' : 'confirmado',
    });
  }

  for (var d = 14; d >= 1; d--) {
    turno('t1', 'marta', d, 152140 - 180 * d, medio: d.isEven ? 'nequi' : 'efectivo', entrega: d == 1 ? 50000 : null, pendiente: d == 1);
    turno('t2', 'julian', d, 187320 - 180 * d, entrega: d % 4 == 0 ? 50000 : null);
    turno('t3', 'diana', d, 96480 - 180 * d, entrega: d == 3 ? 70000 : null);
    if (d > 1 && d.isOdd) turno('t4', 'wilson', d, 398700 - 180 * d);
  }
  turno('t1', 'marta', 0, 152140);
  turno('t2', 'julian', 0, 187320);
  void gasto(String id, String v, String categoria, String que, int valor, int d, {String? conductor, String estado = 'confirmado', String? taller}) => r['gastos']!.add({
        'id': id, 'vehiculo_id': v, 'categoria': categoria, 'descripcion': que, 'valor_cop': valor, 'fecha': dia(d), 'conductor_id': conductor, 'estado': estado, 'taller': taller,
        'creado_por': conductor ?? 'dueno',
      });
  gasto('k1', 't3', 'repuesto', 'Pastillas de freno', 95000, 4, taller: 'Taller La 30 (inventado)');
  gasto('k2', 't1', 'lavado', 'Lavado', 18000, 2);
  gasto('k3', 't2', 'llantas', 'Despinchada', 15000, 0, conductor: 'julian', estado: 'pendiente');
  return r;
}

int min60(int? v) => v == null || v > 60000 ? 60000 : v;
