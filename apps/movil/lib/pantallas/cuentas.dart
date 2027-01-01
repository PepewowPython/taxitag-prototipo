import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import 'inicio.dart';
import 'turnos.dart';

class TextoSaldo extends StatelessWidget {
  const TextoSaldo(this.s, {super.key, this.propio = false});
  final Saldo s;
  final bool propio;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          s.saldo > 0 ? '${propio ? 'Usted debe' : 'Debe'} ${pesos(s.saldo)}' : s.saldo < 0 ? 'A favor ${pesos(-s.saldo)}' : 'A paz y salvo',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (s.porConfirmar != 0) Text('${pesos(s.porConfirmar.abs())} por confirmar'),
      ]);
}

class QuienDebe extends StatelessWidget {
  const QuienDebe(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) {
    final e = n.estado;
    final lista = [for (final u in e.conductores) (u: u, s: e.saldo(u['id'] as String))]
        .where((x) => x.u['rol'] != 'dueno' && x.u['activo'] != false || x.s.saldo != 0 || x.s.porConfirmar != 0)
        .toList()
      ..sort((a, b) => b.s.saldo.compareTo(a.s.saldo));
    final total = lista.fold(0, (t, x) => x.s.saldo > 0 ? t + x.s.saldo : t);
    return ListView(children: [
      Padding(padding: const EdgeInsets.all(16), child: Text('Le deben ${pesos(total)}', style: Theme.of(context).textTheme.headlineSmall)),
      for (final (:u, :s) in lista)
        ListTile(
          title: Text(u['nombre'] as String),
          subtitle: s.porConfirmar == 0 ? null : Text('${pesos(s.porConfirmar.abs())} por confirmar'),
          trailing: s.saldo == 0
              ? const Text('A paz y salvo')
              : Text(s.saldo < 0 ? 'A favor ${pesos(-s.saldo)}' : pesos(s.saldo), style: Theme.of(context).textTheme.titleMedium),
          onTap: () => ir(context, Cuenta(n, u['id'] as String)),
        ),
    ]);
  }
}

class Cuenta extends StatelessWidget {
  const Cuenta(this.n, this.conductor, {super.key});
  final Nucleo n;
  final String conductor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: n,
        builder: (_, _) => Scaffold(
          appBar: AppBar(title: Text(n.estado.nombre(conductor))),
          body: Extracto(n, conductor),
        ),
      );
}

class Extracto extends StatelessWidget {
  const Extracto(this.n, this.conductor, {super.key});
  final Nucleo n;
  final String conductor;

  Future<void> _abonar(BuildContext context) async {
    final c = TextEditingController();
    var medio = 'efectivo';
    final valor = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Registrar abono'),
        content: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
          CampoNumero(c, 'Valor', dinero: true, foco: true),
          DropdownButtonFormField<String>(
            initialValue: medio,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cómo pagó'),
            items: [for (final m in medios.entries) DropdownMenuItem(value: m.key, child: Text(m.value))],
            onChanged: (v) => medio = v!,
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          ListenableBuilder(
            listenable: c,
            builder: (_, _) => TextButton(onPressed: (numero(c.text) ?? 0) > 0 ? () => Navigator.pop(d, numero(c.text)) : null, child: const Text('Guardar')),
          ),
        ],
      ),
    );
    if (valor == null) return;
    n.registrar([
      (tabla: 'movimientos', operacion: 'insert', id: null, datos: {
        'conductor_id': conductor, 'tipo': 'entrega', 'medio': medio, 'valor_cop': valor, 'hecho_en': ahora(),
      }),
    ]);
    if (context.mounted) avisar(context, 'Abono guardado');
  }

  Future<void> _anular(BuildContext context, Renglon r) async {
    final motivo = await pedirMotivo(context, '¿Anular ${pesos(r.valor.abs())}?', detalle: '${r.que}, ${diaCorto(r.fecha)}. Deja de contar en el saldo y queda el motivo.', boton: 'Anular');
    if (motivo == null) return;
    n.registrar([(tabla: n.estado.fila('gastos', r.id) == null ? 'movimientos' : 'gastos', operacion: 'anular', id: r.id, datos: {'motivo_anulacion': motivo})]);
    if (context.mounted) avisar(context, 'Anulado');
  }

  @override
  Widget build(BuildContext context) {
    final filas = n.estado.cuenta(conductor);
    return ListView.builder(
      itemCount: filas.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
              TextoSaldo(n.estado.saldo(conductor), propio: conductor == n.yo),
              if (conductor != n.yo)
                if (n.estado.meta(conductor, n.estado.jornada(conductor)) case final m?) Text('Su meta: que le queden ${pesos(m['meta_cop'] as int)} libres al día. La comparte con usted.'),
              FilledButton.tonal(onPressed: () => _abonar(context), child: const Text('Registrar abono')),
              if (n.estado.esConductor)
                TextButton(onPressed: () => ir(context, CobrarORebajar(n, conductor)), child: const Text('Pedir una rebaja'))
              else if (n.estado.rol == 'dueno' || conductor != n.yo)
                TextButton(onPressed: () => ir(context, CobrarORebajar(n, conductor)), child: const Text('Cobrar o rebajar')),
              if (filas.isEmpty) const Text('Aquí aparecen las cuotas y las entregas.'),
            ]),
          );
        }
        final r = filas[i - 1], dinero = n.estado.fila('movimientos', r.id) ?? n.estado.fila('gastos', r.id);
        return ListTile(
          onTap: dinero != null && n.estado.puedeAnular(dinero) ? () => _anular(context, r) : null,
          title: Text(r.que),
          subtitle: Text('${diaCorto(r.fecha)}${r.estado == 'pendiente' ? ' · por confirmar' : ''}'),
          trailing: Text('${r.valor > 0 ? '+' : ''}${pesos(r.valor)}', style: Theme.of(context).textTheme.titleMedium),
        );
      },
    );
  }
}

/// Pide por qué. Nulo si se arrepiente.
Future<String?> pedirMotivo(BuildContext context, String titulo, {String? detalle, String boton = 'Guardar'}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(titulo),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        if (detalle != null) Text(detalle),
        TextField(controller: c, autofocus: true, maxLength: 200, decoration: const InputDecoration(labelText: 'Motivo')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        // Sin motivo no se puede: el botón se ve apagado en lugar de no hacer nada.
        ListenableBuilder(
          listenable: c,
          builder: (_, _) => TextButton(onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(d, c.text.trim()), child: Text(boton)),
        ),
      ],
    ),
  );
}

/// Sube o baja lo que debe un conductor. Él mismo solo puede pedir una rebaja (RF-12).
class CobrarORebajar extends StatefulWidget {
  const CobrarORebajar(this.n, this.conductor, {super.key});
  final Nucleo n;
  final String conductor;
  @override
  State<CobrarORebajar> createState() => _CobrarORebajarState();
}

class _CobrarORebajarState extends State<CobrarORebajar> {
  final _valor = TextEditingController(), _porque = TextEditingController();
  Estado get e => widget.n.estado;
  late bool _rebaja = e.esConductor;
  late final _turnos = e.filas('turnos').where((t) => t['conductor_id'] == widget.conductor && {'abierto', 'cerrado'}.contains(t['estado']) && t['por_revisar'] != true).toList()
    ..sort((a, b) => (b['abierto_en'] as String).compareTo(a['abierto_en'] as String));
  late String? _turno = _turnos.firstOrNull?['id'] as String?;
  String? _error;

  @override
  void dispose() {
    _valor.dispose();
    _porque.dispose();
    super.dispose();
  }

  void _guardar() {
    final v = numero(_valor.text) ?? 0, porque = _porque.text.trim();
    if (v <= 0) return setState(() => _error = 'Escriba el valor.');
    if (porque.isEmpty) return setState(() => _error = 'Escriba por qué. Queda en la cuenta del conductor.');
    final id = nuevoId();
    widget.n.registrar([
      (tabla: 'movimientos', operacion: 'insert', id: id, datos: {
        'conductor_id': widget.conductor, 'tipo': _rebaja ? 'rebaja' : 'cargo', 'concepto': porque, 'valor_cop': v, 'hecho_en': ahora(),
        if (_rebaja) 'turno_id': ?_turno,
      }),
    ]);
    avisar(context, e.fila('movimientos', id)?['estado'] == 'pendiente' ? 'Guardado. Falta que el dueño lo apruebe.' : 'Guardado');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(e.esConductor ? 'Pedir una rebaja' : e.nombre(widget.conductor))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (!e.esConductor) ...[
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: false, label: Text('Cobrar')), ButtonSegment(value: true, label: Text('Rebajar'))],
              selected: {_rebaja},
              onSelectionChanged: (s) => setState(() => _rebaja = s.first),
            ),
            Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_rebaja ? 'Baja lo que debe.' : 'Sube lo que debe: un daño, una multa o lo que ya debía antes de usar la app.')),
          ],
          CampoNumero(_valor, 'Valor', dinero: true, foco: true),
          const SizedBox(height: 16),
          TextField(controller: _porque, maxLength: 100, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Por qué', helperText: _rebaja ? 'Por ejemplo: se varó medio día' : 'Por ejemplo: rayón en la puerta')),
          if (_rebaja && _turnos.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _turno,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'De qué turno'),
              items: [
                for (final t in _turnos.take(15)) DropdownMenuItem(value: t['id'] as String, child: Text('${e.placa(t['vehiculo_id'])}, ${diaCorto(t['fecha_jornada'] as String)}')),
                const DropdownMenuItem(value: null, child: Text('Ninguno en particular')),
              ],
              onChanged: (v) => _turno = v,
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: Text(e.esConductor ? 'Pedir rebaja' : _rebaja ? 'Rebajar' : 'Cobrar')),
        ]),
      );
}

class PorConfirmar extends StatelessWidget {
  const PorConfirmar(this.n, {super.key});
  final Nucleo n;

  Future<void> _rechazar(BuildContext context, String id, {String titulo = '¿Por qué no lo recibió?'}) async {
    final motivo = await pedirMotivo(context, titulo);
    if (motivo != null) _decidir(id, {'estado': 'rechazado', 'motivo_rechazo': motivo});
  }

  void _decidir(String id, Fila datos) =>
      n.registrar([(tabla: n.estado.fila('gastos', id) == null ? 'movimientos' : 'gastos', operacion: 'decidir', id: id, datos: datos)]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Por confirmar')),
        body: ListenableBuilder(
          listenable: n,
          builder: (_, _) {
            final e = n.estado, lista = e.porConfirmar, gastos = e.gastosPorAprobar;
            if (lista.isEmpty && gastos.isEmpty) return const Center(child: Text('No hay nada por confirmar.'));
            return ListView(padding: const EdgeInsets.all(8), children: [
              for (final g in gastos)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${e.queGasto(g)} · ${pesos(g['valor_cop'] as int)}', style: Theme.of(context).textTheme.titleMedium),
                      Text([e.placa(g['vehiculo_id']), diaCorto(g['fecha'] as String), if (g['taller'] != null) g['taller']].join(' · ')),
                      if (g['conductor_id'] != null) Text('Lo pagó ${e.nombre(g['conductor_id'])}. Si lo aprueba, se descuenta de lo que debe.'),
                      const SizedBox(height: 12),
                      Row(spacing: 8, children: [
                        Expanded(child: OutlinedButton(onPressed: () => _rechazar(context, g['id'] as String, titulo: '¿Por qué no lo aprueba?'), child: const Text('No aprobar', textAlign: TextAlign.center))),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: () => _decidir(g['id'] as String, {'estado': 'confirmado'}),
                            child: const Text('Aprobar'),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                ),
              for (final m in lista)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${e.nombre(m['conductor_id'])} · ${pesos(m['valor_cop'] as int)}', style: Theme.of(context).textTheme.titleMedium),
                      Text('${m['tipo'] == 'rebaja' ? 'Rebaja: ${m['concepto']}' : medios[m['medio']] ?? m['concepto']} · ${horaCorta(DateTime.parse(m['hecho_en'] as String))}'),
                      if (e.parecida(m))
                        Text('Ya hay otra entrega igual ese día. Puede ser la misma.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      const SizedBox(height: 12),
                      Row(spacing: 8, children: [
                        Expanded(child: OutlinedButton(onPressed: () => m['tipo'] == 'rebaja' ? _rechazar(context, m['id'] as String, titulo: '¿Por qué no la aprueba?') : _rechazar(context, m['id'] as String), child: Text(m['tipo'] == 'rebaja' ? 'No aprobar' : 'No lo recibí', textAlign: TextAlign.center))),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: () => _decidir(m['id'] as String, {'estado': 'confirmado'}),
                            child: Text(m['tipo'] == 'rebaja' ? 'Aprobar' : 'Recibí'),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}
