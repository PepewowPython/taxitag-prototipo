import 'estado.dart';

/// Las partes del taxi que se dibujan. Cada mantenimiento o falla cae en una por lo que dice su nombre.
enum Parte {
  motor('Motor'),
  electrico('Batería y luces'),
  llantas('Llantas'),
  frenos('Frenos'),
  suspension('Suspensión'),
  cabina('Cabina y carrocería');

  const Parte(this.nombre);
  final String nombre;
}

/// Las franjas que se tocan, de adelante hacia atrás. Una pieza sola del dibujo es muy pequeña para acertarle con el dedo.
enum Zona {
  adelante('Adelante', {Parte.motor, Parte.electrico, Parte.llantas, Parte.frenos, Parte.suspension}),
  cabina('Cabina', {Parte.cabina}),
  atras('Atrás', {Parte.electrico, Parte.llantas, Parte.frenos, Parte.suspension});

  const Zona(this.nombre, this.partes);
  final String nombre;

  /// Las que se dibujan en esta franja.
  final Set<Parte> partes;
}

/// Cómo está, de mejor a peor. Sin anotar: nadie le ha puesto un mantenimiento ni ha reportado una falla.
enum Revision { sinAnotar, alDia, pronto, vencido }

Revision peorRevision(Iterable<Revision> r) => r.fold(Revision.sinAnotar, (a, b) => b.index > a.index ? b : a);

// En orden: "líquido de frenos" es de frenos y no de motor, y "direccional" es una luz y no la dirección.
const _pistas = <(Parte, List<String>)>[
  // "fren" sola atraparía "frente": se nombran las formas de frenar.
  (Parte.frenos, ['freno', 'frena', 'frene', 'pastilla']),
  (Parte.llantas, ['llanta', 'rotacion', 'alineacion', 'balanceo', 'pinch', 'despinch', 'rin', 'rines']),
  (Parte.electrico, ['bateria', 'luz', 'luces', 'bombillo', 'farol', 'stop', 'direccional', 'electric', 'alternador', 'arranque', 'pito']),
  (Parte.suspension, ['suspension', 'amortigu', 'tijera', 'rotula', 'terminal', 'direccion', 'espiral']),
  (
    Parte.motor,
    [
      'aceite',
      'filtro',
      'bujia',
      'correa',
      'motor',
      'radiador',
      'refrigerante',
      'recalient',
      'temperatura',
      'embrague',
      'clutch',
      'caja',
      'inyector',
      'gasolina',
      'combustible',
      'escape',
      'exosto',
      'humo',
    ],
  ),
];

const _luces = ['luz', 'luces', 'bombillo', 'farol', 'direccional'];

List<String> _palabras(String texto) {
  var t = texto.toLowerCase();
  for (final (a, b) in const [('á', 'a'), ('é', 'e'), ('í', 'i'), ('ó', 'o'), ('ú', 'u'), ('ü', 'u')]) {
    t = t.replaceAll(a, b);
  }
  return t.split(RegExp('[^a-zñ]+')).where((w) => w.isNotEmpty).toList();
}

/// Dónde queda en el taxi lo que dice [texto]. Sin pistas, va a la cabina. "Delantera" o "trasera" lo dejan en una sola franja.
({Parte parte, Set<Zona> zonas}) ubicar(String texto) {
  final w = _palabras(texto);
  bool hay(List<String> pistas) => w.any((x) => pistas.any(x.startsWith));
  final parte = _pistas.where((p) => hay(p.$2)).firstOrNull?.$1 ?? Parte.cabina;
  final adelante = hay(const ['delanter', 'frente']), atras = hay(const ['traser', 'atras', 'stop']);
  final soloAtras = atras && !adelante, soloAdelante = adelante && !atras;
  final zonas = switch (parte) {
    Parte.motor => {Zona.adelante},
    Parte.cabina => {Zona.cabina},
    _ when soloAtras => {Zona.atras},
    _ when soloAdelante => {Zona.adelante},
    // La batería va adelante; una luz sin decir cuál puede ser cualquiera.
    Parte.electrico => hay(_luces) ? {Zona.adelante, Zona.atras} : {Zona.adelante},
    _ => {Zona.adelante, Zona.atras},
  };
  return (parte: parte, zonas: zonas);
}

/// Un mantenimiento o una falla abierta, ya ubicado en el dibujo.
typedef Revisado = ({Parte parte, Set<Zona> zonas, Revision revision, Fila fila, bool falla});

/// Lo que se sabe de cada parte de un taxi. Una falla abierta cuenta como vencida.
List<Revisado> revisados(Estado e, Object? taxi) => [
  for (final f in e.fallas(taxi))
    if (ubicar(f['descripcion'] as String) case final u) (parte: u.parte, zonas: u.zonas, revision: Revision.vencido, fila: f, falla: true),
  if (!e.esConductor) // el conductor no ve los gastos de los demás y saldría mal, como en asuntos()
    for (final m in e.mantenimientos(taxi))
      if (ubicar(m['nombre'] as String) case final u)
        (parte: u.parte, zonas: u.zonas, revision: Revision.values[e.cuandoToca(m).nivel + 1], fila: m, falla: false),
];

/// Cómo está una parte en una franja, o la franja entera si no se dice la parte.
Revision revisionDe(List<Revisado> r, Zona z, [Parte? p]) => peorRevision([
  for (final x in r)
    if (x.zonas.contains(z) && (p == null || x.parte == p)) x.revision,
]);
