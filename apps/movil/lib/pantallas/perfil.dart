import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import '../tema.dart';
import 'gastos.dart';
import 'inicio.dart';
import 'turnos.dart';

/// Cómo va el día frente a la meta. Se ve en Mi turno y en el Perfil.
class TarjetaMeta extends StatelessWidget {
  const TarjetaMeta(this.n, {super.key, this.enPerfil = false});
  final Nucleo n;
  final bool enPerfil;

  @override
  Widget build(BuildContext context) {
    final e = n.estado, tt = Theme.of(context).textTheme, fecha = e.jornada(n.yo), d = e.dia(fecha), meta = e.meta(n.yo, fecha)?['meta_cop'] as int?;
    final falta = (meta ?? 0) - d.libre;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enPerfil ? null : () => ir(context, Scaffold(appBar: AppBar(title: const Text('Mi perfil')), body: ListenableBuilder(listenable: n, builder: (_, _) => n.dentro ? Perfil(n) : const SizedBox()))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
            Text(meta == null ? 'Mi día' : 'Meta de hoy: ${pesos(meta)} libres', style: tt.titleMedium),
            if (meta != null)
              LinearProgressIndicator(
                value: (d.libre / meta).clamp(0, 1).toDouble(), minHeight: 10, borderRadius: BorderRadius.circular(5), color: Colores.marca,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                semanticsLabel: 'Avance de la meta', semanticsValue: '${(d.libre / meta * 100).clamp(0, 100).round()} %',
              ),
            Text(
              d.libre < 0
                  ? 'Le faltan ${pesos(-d.libre)} para cubrir la cuota y los gastos.'
                  : meta == null
                      ? 'Le quedan ${pesos(d.libre)} libres.'
                      : falta <= 0 ? '¡Meta cumplida! Le quedan ${pesos(d.libre)} libres.' : 'Lleva ${pesos(d.libre)} libres. Le faltan ${pesos(falta)}.',
            ),
            Text('Recogido ${pesos(d.recogido)} − cuota ${pesos(d.cuota)} − gastos ${pesos(d.gastado)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            Row(spacing: 8, children: [
              Expanded(child: OutlinedButton(onPressed: () => anotarEnCuaderno(context, n, 'ingreso'), child: const Text('+ Recogí', textAlign: TextAlign.center))),
              Expanded(child: OutlinedButton(onPressed: () => anotarEnCuaderno(context, n, 'gasto'), child: const Text('− Gasté', textAlign: TextAlign.center))),
            ]),
          ]),
        ),
      ),
    );
  }
}

Future<void> anotarEnCuaderno(BuildContext context, Nucleo n, String tipo) async {
  final valor = TextEditingController(), nota = TextEditingController();
  final ingreso = tipo == 'ingreso';
  final si = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(ingreso ? '¿Cuánto recogió?' : '¿Cuánto gastó?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          CampoNumero(valor, 'Valor', dinero: true, foco: true),
          TextField(controller: nota, maxLength: 60, decoration: InputDecoration(labelText: 'Nota (opcional)', helperText: ingreso ? 'Por ejemplo: la mañana' : 'Por ejemplo: gasolina, almuerzo')),
          Text(ingreso ? 'Solo lo ve usted.' : 'Solo lo ve usted, y no cambia lo que debe. Lo que pagó por el taxi va en «Anotar gasto del taxi».'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
        ListenableBuilder(
          listenable: valor,
          builder: (_, _) => TextButton(onPressed: (numero(valor.text) ?? 0) > 0 ? () => Navigator.pop(d, true) : null, child: const Text('Guardar')),
        ),
      ],
    ),
  );
  if (si != true || !n.dentro) return;
  final texto = nota.text.trim();
  n.registrar([
    (tabla: 'cuaderno', operacion: 'insert', id: null, datos: {
      'conductor_id': n.yo, 'fecha': n.estado.jornada(n.yo), 'tipo': tipo, 'valor_cop': numero(valor.text), 'nota': texto.isEmpty ? null : texto,
    }),
  ]);
}

/// Lo del conductor: su meta, quién la ve, su cuaderno y los taxis que maneja.
class Perfil extends StatelessWidget {
  const Perfil(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) {
    final e = n.estado, tt = Theme.of(context).textTheme, yo = e.fila('usuarios', n.yo), fecha = e.jornada(n.yo);
    final meta = e.meta(n.yo, fecha), hoy = e.cuaderno(fecha), base = DateTime.parse('${fecha}T12:00:00Z');
    final antes = [for (var i = 1; i <= 7; i++) base.subtract(Duration(days: i)).toIso8601String().substring(0, 10)].where((f) => e.cuaderno(f).isNotEmpty).toList();
    final taxis = [for (final v in e.taxis) if (e.puedeTomar(v['id'], n.yo)) v];
    final gastos = e.filas('gastos').where((g) => g['conductor_id'] == n.yo && g['anulado_por'] == null).toList()
      ..sort((a, b) => (b['fecha'] as String).compareTo(a['fecha'] as String));
    Widget titulo(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 24, 16, 4), child: Semantics(header: true, child: Text(t, style: tt.titleMedium)));
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), child: Text(yo?['nombre'] as String? ?? '', style: tt.headlineSmall)),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TarjetaMeta(n, enPerfil: true)),
      ListTile(
        leading: const Icon(Icons.flag),
        title: Text(meta == null ? 'Poner una meta diaria' : 'Cambiar mi meta'),
        subtitle: Text(meta == null ? 'Cuánto quiere que le quede libre' : '${pesos(meta['meta_cop'] as int)} ${meta['solo_dia'] == true ? 'solo hoy' : 'todos los días'}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => ir(context, PonerMeta(n)),
      ),
      if (e.rol != 'dueno')
        SwitchListTile(
          secondary: const Icon(Icons.visibility),
          title: const Text('El dueño puede ver mi meta'),
          subtitle: const Text('Lo que recoge y gasta no lo ve nadie más, aunque esto esté encendido.'),
          value: yo?['comparte_metas'] == true,
          onChanged: (si) => n.registrar([(tabla: 'usuarios', operacion: 'update', id: n.yo, datos: {'comparte_metas': si})]),
        ),
      if (hoy.isNotEmpty) ...[
        titulo('Mi cuaderno de hoy'),
        for (final c in hoy)
          ListTile(
            title: Text(c['nota'] as String? ?? (c['tipo'] == 'ingreso' ? 'Recogí' : 'Gasté')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${c['tipo'] == 'ingreso' ? '+' : '−'}${pesos(c['valor_cop'] as int)}', style: tt.titleMedium),
              IconButton(
                tooltip: 'Quitar',
                icon: const Icon(Icons.close),
                onPressed: () => n.registrar([(tabla: 'cuaderno', operacion: 'anular', id: c['id'] as String, datos: {'motivo_anulacion': 'Quitado por quien lo escribió'})]),
              ),
            ]),
          ),
      ],
      if (antes.isNotEmpty) ...[
        titulo('Días anteriores'),
        for (final f in antes)
          ListTile(
            title: Text(diaCorto(f)),
            subtitle: switch (e.meta(n.yo, f)?['meta_cop'] as int?) { null => null, final m => Text(e.dia(f).libre >= m ? 'Cumplió la meta' : 'Le faltaron ${pesos(m - e.dia(f).libre)}') },
            trailing: Text('${pesos(e.dia(f).libre)} libres', style: tt.titleMedium),
          ),
      ],
      if (taxis.isNotEmpty) titulo('Taxis que manejo'),
      for (final v in taxis)
        ListTile(
          leading: const Icon(Icons.local_taxi),
          title: Text(placaBonita(v['placa'] as String), style: tt.titleMedium),
          subtitle: Text(e.asuntos(v['id']).isEmpty ? 'Sin novedades' : e.asuntos(v['id']).map((a) => a.texto).join('\n')),
        ),
      titulo('Gastos del taxi que pagué'),
      if (gastos.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('Repuestos, mantenimientos y demás. Siempre con su precio.')),
      for (final g in gastos.take(10))
        ListTile(
          title: Text(e.queGasto(g)),
          subtitle: Text([
            '${diaCorto(g['fecha'] as String)} · ${e.placa(g['vehiculo_id'])}',
            switch (g['estado']) { 'pendiente' => 'Falta que lo aprueben', 'rechazado' => 'No lo aprobaron: ${g['motivo_rechazo'] ?? ''}', _ => 'Aprobado' },
          ].join('\n')),
          trailing: Text(pesos(g['valor_cop'] as int), style: tt.titleMedium),
        ),
      if (taxis.isNotEmpty || e.rol == 'dueno')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton(onPressed: () => ir(context, AnotarGasto(n)), child: const Text('Anotar gasto del taxi')),
        ),
    ]);
  }
}

class PonerMeta extends StatefulWidget {
  const PonerMeta(this.n, {super.key});
  final Nucleo n;
  @override
  State<PonerMeta> createState() => _PonerMetaState();
}

class _PonerMetaState extends State<PonerMeta> {
  late final Fila? _actual = widget.n.estado.meta(widget.n.yo, _hoy);
  late final _valor = TextEditingController(text: _actual == null ? '' : miles(_actual['meta_cop'] as int));
  late final String _hoy = widget.n.estado.jornada(widget.n.yo);
  bool _solo = false;
  String? _error;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  void _guardar(int? v) {
    if (v == null) return setState(() => _error = 'Escriba cuánto quiere que le quede.');
    widget.n.registrar([(tabla: 'metas', operacion: 'insert', id: null, datos: {'conductor_id': widget.n.yo, 'desde': _hoy, 'solo_dia': _solo, 'meta_cop': v})]);
    avisar(context, v == 0 ? 'Meta quitada' : 'Meta guardada');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.n.estado, d = e.dia(_hoy), v = numero(_valor.text) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi meta diaria')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        CampoNumero(_valor, 'Quiero que me queden libres', dinero: true, foco: true, alCambiar: () => setState(() => _error = null), ayuda: 'Después de pagar la cuota y sus gastos del día'),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Todos los días')), ButtonSegment(value: true, label: Text('Solo hoy'))],
          selected: {_solo},
          onSelectionChanged: (s) => setState(() => _solo = s.first),
        ),
        if (v > 0 && d.cuota > 0) Padding(padding: const EdgeInsets.only(top: 16), child: Text('Con la cuota de hoy (${pesos(d.cuota)}) necesita recoger ${pesos(v + d.cuota + d.gastado)}, más lo que gaste en gasolina.')),
        TextoError(_error),
        const SizedBox(height: 24),
        FilledButton(onPressed: () => _guardar(numero(_valor.text)), child: const Text('Guardar')),
        if (_actual != null) TextButton(onPressed: () => _guardar(0), child: Text(_solo ? 'No tener meta hoy' : 'Quitar la meta')),
      ]),
    );
  }
}
