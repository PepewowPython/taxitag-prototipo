import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import '../dominio/partes.dart';
import 'ajustes.dart';
import 'diagrama.dart';
import 'gastos.dart';
import 'inicio.dart';
import 'turnos.dart';

/// Cuánto deja cada taxi en el mes y qué necesita. Para quien no tiene taller propio.
class MisTaxis extends StatefulWidget {
  const MisTaxis(this.n, {super.key});
  final Nucleo n;
  @override
  State<MisTaxis> createState() => _MisTaxisState();
}

class _MisTaxisState extends State<MisTaxis> {
  String _mes = fechaBogota(DateTime.now()).substring(0, 7);

  void _mover(int m) {
    final d = DateTime(int.parse(_mes.substring(0, 4)), int.parse(_mes.substring(5)) + m);
    setState(() => _mes = '${d.year}-${'${d.month}'.padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.n.estado, tt = Theme.of(context).textTheme, actual = _mes == fechaBogota(DateTime.now()).substring(0, 7);
    final lista = [for (final v in e.taxis) (v: v, r: e.resumen(v['id'], _mes))];
    final total = lista.fold(0, (s, x) => s + x.r.deja);
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Row(children: [
        IconButton(onPressed: () => _mover(-1), tooltip: 'Mes anterior', icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(mesLargo(_mes), textAlign: TextAlign.center, style: tt.titleMedium)),
        IconButton(onPressed: actual ? null : () => _mover(1), tooltip: 'Mes siguiente', icon: const Icon(Icons.chevron_right)),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Dejan ${pesos(total)}', style: tt.headlineSmall),
          const Text('Cuotas menos rebajas y gastos aprobados. Incluye lo que aún le deben.'),
        ]),
      ),
      if (lista.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Todavía no hay taxis. Agréguelos en Ajustes.')),
      for (final x in lista)
        if (e.asuntos(x.v['id']) case final a)
          ListTile(
            leading: Icon(a.isEmpty ? Icons.local_taxi : a.first.nivel >= 2 ? Icons.error_outline : Icons.event, color: a.isNotEmpty && a.first.nivel >= 2 ? Theme.of(context).colorScheme.error : null),
            title: Text(placaBonita(x.v['placa'] as String), style: tt.titleMedium),
            subtitle: Text(['Cuotas ${pesos(x.r.cuotas)} · gastos ${pesos(x.r.gastos)}', if (a.isNotEmpty) a.first.texto].join('\n')),
            trailing: Text(pesos(x.r.deja), style: tt.titleMedium),
            onTap: () => ir(context, FichaTaxi(widget.n, x.v['id'] as String)),
          ),
    ]);
  }
}

class FichaTaxi extends StatefulWidget {
  const FichaTaxi(this.n, this.id, {super.key});
  final Nucleo n;
  final String id;
  @override
  State<FichaTaxi> createState() => _FichaTaxiState();
}

class _FichaTaxiState extends State<FichaTaxi> {
  Nucleo get n => widget.n;
  String get id => widget.id;

  /// La franja del dibujo que se tocó. Sin ninguna, se ve la leyenda.
  Zona? _zona;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: n,
        builder: (_, _) {
          if (!n.dentro) return const Scaffold();
          final e = n.estado, c = Theme.of(context).colorScheme, tt = Theme.of(context).textTheme, r = e.resumen(id, fechaBogota(DateTime.now()).substring(0, 7));
          final fallas = e.fallas(id), planes = e.mantenimientos(id), gastos = e.gastosDe(id), partes = revisados(e, id);
          Color? color(int nivel) => nivel >= 2 ? c.error : null;
          Widget titulo(String t, {VoidCallback? agregar, String que = ''}) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
                child: Row(children: [
                  Expanded(child: Semantics(header: true, child: Text(t, style: tt.titleMedium))),
                  if (agregar != null) IconButton(onPressed: agregar, tooltip: que, icon: const Icon(Icons.add)),
                ]),
              );
          return Scaffold(
            appBar: AppBar(title: Text(e.placa(id)), actions: [IconButton(onPressed: () => ir(context, Taxi(n, id)), tooltip: 'Datos, cuota y conductores', icon: const Icon(Icons.edit))]),
            body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Este mes deja ${pesos(r.deja)}', style: tt.headlineSmall),
                  Text('Cuotas ${pesos(r.cuotas)} · rebajas ${pesos(r.rebajas)} · gastos ${pesos(r.gastos)}'),
                  Text('${miles(e.fila('vehiculos', id)?['km_actual'] as int? ?? 0)} km'),
                ]),
              ),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: FilledButton(onPressed: () => ir(context, AnotarGasto(n, taxi: id)), child: const Text('Anotar gasto'))),
              titulo('Repuestos'),
              SizedBox(
                height: 300,
                child: DiagramaTaxi(revisados: partes, zona: _zona, alTocar: (z) => setState(() => _zona = _zona == z ? null : z)),
              ),
              ..._panel(context, partes),
              titulo('Fallas', agregar: () => ir(context, ReportarFalla(n, taxi: id)), que: 'Reportar una falla'),
              if (fallas.isEmpty) const _Vacio('Ninguna abierta.'),
              for (final f in fallas)
                ListTile(
                  leading: Icon(Icons.report_problem, color: c.error),
                  title: Text(f['descripcion'] as String),
                  subtitle: Text(['${e.nombre(f['creado_por'])}, ${horaCorta(DateTime.parse(f['desde'] as String))}', if (f['parado'] == true) 'No puede trabajar así'].join('\n')),
                  trailing: _Accion(TextButton(onPressed: () => ir(context, AnotarGasto(n, taxi: id, falla: f)), child: const Text('Arreglada'))),
                ),
              titulo('Mantenimiento', agregar: () => ir(context, EditarMantenimiento(n, id)), que: 'Agregar mantenimiento'),
              if (planes.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                    const Text('La app le avisa cuándo toca, por kilómetros o por meses.'),
                    OutlinedButton(onPressed: () => ir(context, ListaUsual(n, id)), child: const Text('Empezar con la lista usual')),
                  ]),
                ),
              for (final m in planes)
                if (e.cuandoToca(m) case final t)
                  ListTile(
                    leading: Icon(t.nivel >= 2 ? Icons.error_outline : Icons.build, color: color(t.nivel)),
                    title: Text(m['nombre'] as String),
                    subtitle: Text(t.texto, style: TextStyle(color: color(t.nivel))),
                    trailing: _Accion(TextButton(onPressed: () => ir(context, AnotarGasto(n, taxi: id, mantenimiento: m)), child: const Text('Se hizo'))),
                    onTap: () => ir(context, EditarMantenimiento(n, id, m: m)),
                  ),
              titulo('Papeles'),
              for (final t in papelesTaxi.entries)
                if (e.papel(id, t.key) case final p)
                  ListTile(
                    leading: Icon(Icons.description, color: p == null ? null : color(e.nivelPapel(p))),
                    title: Text(t.value),
                    subtitle: Text(p == null ? 'Sin fecha' : textoVence(p['vence'] as String), style: TextStyle(color: p == null ? null : color(e.nivelPapel(p)))),
                    trailing: Text(p == null ? 'Poner' : 'Renovar', style: tt.labelLarge),
                    onTap: () => ir(context, PonerPapel(n, id, t.key)),
                  ),
              titulo('Gastos'),
              if (gastos.isEmpty) const _Vacio('Todavía no hay gastos.'),
              for (final g in gastos.take(30))
                ListTile(
                  title: Text(e.queGasto(g)),
                  subtitle: Text([
                    [fechaLarga(g['fecha'] as String), if (g['taller'] != null) g['taller']].join(' · '),
                    '${g['conductor_id'] == null ? 'Lo pagó la empresa' : 'Lo pagó ${e.nombre(g['conductor_id'])}'}${g['estado'] == 'pendiente' ? ' · por aprobar' : ''}',
                  ].join('\n')),
                  trailing: Text(pesos(g['valor_cop'] as int), style: tt.titleMedium),
                ),
            ]),
          );
        },
      );

  /// Debajo del dibujo: la leyenda, o lo que hay en la franja tocada, parte por parte.
  List<Widget> _panel(BuildContext context, List<Revisado> partes) {
    final c = Theme.of(context).colorScheme, tt = Theme.of(context).textTheme, e = n.estado;
    final z = _zona;
    if (z == null) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            const Text('Toque adelante, la cabina o atrás para ver qué toca en cada parte.'),
            Wrap(spacing: 16, runSpacing: 4, children: [
              for (final r in Revision.values.reversed)
                if (aspecto(r, c) case final a)
                  Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [Icon(a.icono, size: 18, color: a.color), Text(a.texto)]),
            ]),
          ]),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
        child: Row(children: [
          Expanded(child: Text(z.nombre, style: tt.titleSmall)),
          TextButton(onPressed: () => setState(() => _zona = null), child: const Text('Cerrar')),
        ]),
      ),
      for (final p in z.partes)
        ...switch ([for (final x in partes) if (x.parte == p && x.zonas.contains(z)) x]) {
          final lista when lista.isEmpty => [
              ListTile(
                leading: Icon(aspecto(Revision.sinAnotar, c).icono, color: aspecto(Revision.sinAnotar, c).color),
                title: Text(p.nombre),
                subtitle: const Text('Sin anotar'),
                trailing: e.esConductor ? null : _Accion(TextButton(onPressed: () => ir(context, EditarMantenimiento(n, id, sugerido: sugerencia(p, z))), child: const Text('Anotar'))),
              ),
            ],
          final lista => [
              for (final x in lista)
                if (aspecto(x.revision, c) case final a)
                  ListTile(
                    leading: Icon(a.icono, color: a.color),
                    title: Text((x.falla ? x.fila['descripcion'] : x.fila['nombre']) as String),
                    subtitle: Text([
                      p.nombre,
                      if (x.falla) _si(x.fila['parado']) ? 'Falla, no puede trabajar así' : 'Falla reportada' else e.cuandoToca(x.fila).texto,
                    ].join(' · ')),
                    trailing: _Accion(TextButton(
                      onPressed: () => ir(context, x.falla ? AnotarGasto(n, taxi: id, falla: x.fila) : AnotarGasto(n, taxi: id, mantenimiento: x.fila)),
                      child: Text(x.falla ? 'Arreglada' : 'Se hizo'),
                    )),
                    onTap: x.falla ? null : () => ir(context, EditarMantenimiento(n, id, m: x.fila)),
                  ),
            ],
        },
    ];
  }

  static bool _si(Object? v) => v == true;
}

/// Lo que se propone anotar en una parte que no tiene nada: lo de la lista usual, si hay.
/// Tiene que caer en la misma franja donde se tocó, o seguiría diciendo «Sin anotar».
({String nombre, int? km, int? meses})? sugerencia(Parte p, [Zona z = Zona.adelante]) => switch (p) {
      Parte.motor => listaUsual[0],
      Parte.frenos => listaUsual[1],
      Parte.llantas => listaUsual[2],
      Parte.electrico when z == Zona.atras => (nombre: 'Revisión de luces traseras', km: null, meses: 6),
      Parte.electrico => listaUsual[6],
      Parte.suspension => (nombre: 'Revisión de suspensión', km: 20000, meses: null),
      Parte.cabina => null,
    };

/// El botón al lado de un renglón. Con la letra muy grande no crece más, para que el nombre de la pieza no quede de a una palabra por línea.
class _Accion extends StatelessWidget {
  const _Accion(this.boton);
  final Widget boton;
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: boton);
}

class _Vacio extends StatelessWidget {
  const _Vacio(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text(t));
}

/// Crea o corrige un mantenimiento. Lo que ya se hizo se cuenta desde el kilometraje y la fecha que se escriban.
class EditarMantenimiento extends StatefulWidget {
  const EditarMantenimiento(this.n, this.taxi, {super.key, this.m, this.sugerido});
  final Nucleo n;
  final String taxi;
  final Fila? m;

  /// Para uno nuevo: con qué llenar el formulario, que se puede cambiar.
  final ({String nombre, int? km, int? meses})? sugerido;
  @override
  State<EditarMantenimiento> createState() => _EditarMantenimientoState();
}

class _EditarMantenimientoState extends State<EditarMantenimiento> {
  late final _nombre = TextEditingController(text: widget.m?['nombre'] as String? ?? widget.sugerido?.nombre);
  late final _cada = TextEditingController(text: switch (widget.m?['cada_km'] ?? widget.sugerido?.km) { final int k => miles(k), _ => '' });
  late final _meses = TextEditingController(text: '${widget.m?['cada_meses'] ?? widget.sugerido?.meses ?? ''}');
  late final _ultimo = TextEditingController(text: miles(widget.n.estado.fila('vehiculos', widget.taxi)?['km_actual'] as int? ?? 0));
  String _fecha = fechaBogota(DateTime.now());
  String? _error;

  @override
  void dispose() {
    for (final c in [_nombre, _cada, _meses, _ultimo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _guardar() {
    final km = numero(_cada.text), meses = numero(_meses.text), nombre = _nombre.text.trim(), ultimo = numero(_ultimo.text);
    final problema = switch (null) {
      _ when nombre.isEmpty => 'Escriba el nombre.',
      _ when (km ?? 0) == 0 && (meses ?? 0) == 0 => 'Diga cada cuántos kilómetros o cada cuántos meses.',
      _ when (meses ?? 0) > 240 => 'Revise los meses.',
      _ when widget.m == null && ultimo == null => 'Escriba con cuántos kilómetros se hizo la última vez.',
      _ => null,
    };
    if (problema != null) return setState(() => _error = problema);
    final datos = <String, Object?>{'nombre': nombre, 'cada_km': km == 0 ? null : km, 'cada_meses': meses == 0 ? null : meses};
    widget.n.registrar([
      widget.m == null
          ? (tabla: 'mantenimientos', operacion: 'insert', id: null, datos: {'vehiculo_id': widget.taxi, ...datos, 'ultimo_km': ultimo, 'ultima_fecha': _fecha})
          : (tabla: 'mantenimientos', operacion: 'update', id: widget.m!['id'] as String, datos: datos),
    ]);
    avisar(context, 'Mantenimiento guardado');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.m == null ? 'Nuevo mantenimiento' : 'Mantenimiento')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _nombre, autofocus: widget.m == null, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Qué se hace', helperText: 'Por ejemplo: cambio de aceite')),
          const SizedBox(height: 16),
          CampoNumero(_cada, 'Cada cuántos kilómetros'),
          const SizedBox(height: 16),
          TextField(controller: _meses, keyboardType: TextInputType.number, inputFormatters: [Miles()], decoration: const InputDecoration(labelText: 'Cada cuántos meses', suffixText: 'meses', helperText: 'Con uno basta. Si pone los dos, avisa con lo que llegue primero.', helperMaxLines: 2)),
          if (widget.m == null) ...[
            const SizedBox(height: 24),
            Text('La última vez que se hizo', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            CampoNumero(_ultimo, 'Kilometraje', ayuda: 'Si no sabe, deje el de hoy'),
            const SizedBox(height: 16),
            BotonFecha('Fecha', _fecha, (v) => setState(() => _fecha = v)),
          ],
          TextoError(_error),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: const Text('Guardar')),
          if (widget.m != null)
            TextButton(
              onPressed: () async {
                // No hay cómo volver a prenderlo desde la app: se pregunta antes.
                final si = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text('¿Dejar de avisar «${widget.m!['nombre']}»?'),
                    content: const Text('Sale de la ficha y del dibujo del taxi. Los gastos que ya tiene se conservan.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                      TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Dejar de avisar')),
                    ],
                  ),
                );
                if (si != true || !context.mounted) return;
                widget.n.registrar([(tabla: 'mantenimientos', operacion: 'update', id: widget.m!['id'] as String, datos: {'activo': false})]);
                avisar(context, 'Ya no se avisa. Sus gastos se conservan');
                Navigator.of(context).pop();
              },
              child: const Text('Dejar de avisar'),
            ),
        ]),
      );
}

/// Punto de partida. Son valores comunes, no los del fabricante.
const listaUsual = <({String nombre, int? km, int? meses})>[
  (nombre: 'Cambio de aceite y filtro', km: 5000, meses: 6),
  (nombre: 'Revisión de frenos', km: 10000, meses: null),
  (nombre: 'Rotación y alineación de llantas', km: 10000, meses: null),
  (nombre: 'Filtro de aire', km: 15000, meses: null),
  (nombre: 'Bujías', km: 30000, meses: null),
  (nombre: 'Líquido de frenos', km: null, meses: 12),
  (nombre: 'Batería', km: null, meses: 24),
];

class ListaUsual extends StatefulWidget {
  const ListaUsual(this.n, this.taxi, {super.key});
  final Nucleo n;
  final String taxi;
  @override
  State<ListaUsual> createState() => _ListaUsualState();
}

class _ListaUsualState extends State<ListaUsual> {
  final _si = {for (var i = 0; i < listaUsual.length; i++) i};

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lista usual')),
        body: ListView(children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Son valores comunes para empezar. Compárelos con el manual del carro y cámbielos después. Se cuentan desde hoy.')),
          for (final (i, x) in listaUsual.indexed)
            CheckboxListTile(
              title: Text(x.nombre),
              subtitle: Text('Cada ${[if (x.km != null) '${miles(x.km!)} km', if (x.meses != null) '${x.meses} meses'].join(' o ')}'),
              value: _si.contains(i),
              onChanged: (v) => setState(() => v! ? _si.add(i) : _si.remove(i)),
            ),
        ]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _si.isEmpty
                ? null
                : () {
                    final km = widget.n.estado.fila('vehiculos', widget.taxi)?['km_actual'] as int? ?? 0;
                    widget.n.registrar([
                      for (final (i, x) in listaUsual.indexed)
                        if (_si.contains(i))
                          (tabla: 'mantenimientos', operacion: 'insert', id: null, datos: {
                            'vehiculo_id': widget.taxi, 'nombre': x.nombre, 'cada_km': x.km, 'cada_meses': x.meses, 'ultimo_km': km, 'ultima_fecha': fechaBogota(DateTime.now()),
                          }),
                    ]);
                    avisar(context, 'Lista agregada');
                    Navigator.of(context).pop();
                  },
            child: Text('Agregar ${_si.length}'),
          ),
        ),
      );
}

class PonerPapel extends StatefulWidget {
  const PonerPapel(this.n, this.taxi, this.tipo, {super.key});
  final Nucleo n;
  final String taxi, tipo;
  @override
  State<PonerPapel> createState() => _PonerPapelState();
}

class _PonerPapelState extends State<PonerPapel> {
  final _valor = TextEditingController();
  String? _vence, _error;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_vence == null) return setState(() => _error = 'Elija la fecha de vencimiento.');
    final actual = widget.n.estado.papel(widget.taxi, widget.tipo), valor = numero(_valor.text) ?? 0;
    final corrige = actual != null && (actual['vence'] as String).compareTo(_vence!) >= 0;
    widget.n.registrar([
      // Con una fecha anterior se está corrigiendo la que había: si no se anula, seguiría contando la otra (RN-31).
      if (corrige) (tabla: 'papeles', operacion: 'anular', id: actual['id'] as String, datos: {'motivo_anulacion': 'Fecha corregida'}),
      (tabla: 'papeles', operacion: 'insert', id: null, datos: {'vehiculo_id': widget.taxi, 'tipo': widget.tipo, 'vence': _vence}),
      if (valor > 0)
        (tabla: 'gastos', operacion: 'insert', id: null, datos: {
          'vehiculo_id': widget.taxi, 'conductor_id': null, 'categoria': widget.tipo == 'soat' || widget.tipo.startsWith('seguro') ? 'seguro' : 'tramite',
          'descripcion': papelesTaxi[widget.tipo], 'valor_cop': valor, 'fecha': fechaBogota(DateTime.now()),
        }),
    ]);
    avisar(context, 'Fecha guardada');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(papelesTaxi[widget.tipo]!)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.n.estado.placa(widget.taxi), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          BotonFecha('Vence', _vence, (v) => setState(() { _vence = v; _error = null; }), futura: true),
          const SizedBox(height: 8),
          const Text('Copie la fecha que está impresa en el papel.'),
          const SizedBox(height: 16),
          CampoNumero(_valor, 'Cuánto costó (opcional)', dinero: true, ayuda: 'Si lo pone, queda como gasto de este taxi, hoy'),
          TextoError(_error),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: const Text('Guardar')),
        ]),
      );
}
