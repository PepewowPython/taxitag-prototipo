import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import 'inicio.dart';
import 'turnos.dart';

DateTime _hora(Fila t) => DateTime.parse(t['abierto_en'] as String);

/// Dos turnos a la misma hora, con el mismo taxi o la misma persona (RN-16). Quien administra dice qué ocurrió.
class ResolverCruce extends StatelessWidget {
  const ResolverCruce(this.n, this.turno, {super.key});
  final Nucleo n;
  final String turno;

  void _listo(BuildContext context) {
    if (!context.mounted || n.estado.fila('turnos', turno)?['por_revisar'] == true) return;
    avisar(context, 'Cruce resuelto');
    Navigator.of(context).pop();
  }

  Future<void> _anular(BuildContext context, Fila t) async {
    final motivo = TextEditingController();
    final si = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Anular este turno?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
            Text('${n.estado.nombre(t['conductor_id'])} deja de deber esta cuota. Lo que haya entregado sigue en su cuenta. No se puede deshacer.'),
            TextField(controller: motivo, maxLength: 200, decoration: const InputDecoration(labelText: 'Motivo', helperText: 'Por ejemplo: no trabajó, está repetido')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          ListenableBuilder(
            listenable: motivo,
            builder: (_, _) => TextButton(onPressed: motivo.text.trim().isEmpty ? null : () => Navigator.pop(d, true), child: const Text('Anular')),
          ),
        ],
      ),
    );
    if (si != true) return;
    n.registrar([(tabla: 'turnos', operacion: 'anular', id: t['id'] as String, datos: {'motivo_anulacion': motivo.text.trim()})]);
    if (context.mounted) _listo(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Turnos cruzados')),
        body: ListenableBuilder(
          listenable: n,
          builder: (context, _) {
            final e = n.estado, este = e.fila('turnos', turno);
            if (este == null || este['por_revisar'] != true) {
              return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Este turno ya no se cruza con otro.', textAlign: TextAlign.center)));
            }
            final todos = [este, ...e.cruzados(este)]..sort((a, b) => _hora(a).compareTo(_hora(b)));
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Estos turnos ocurrieron a la misma hora. Diga a qué hora terminó uno, o anule el que no fue.'),
              const SizedBox(height: 12),
              for (final (i, t) in todos.indexed) _tarjeta(context, t, todos.skip(i + 1).where((x) => _hora(x).isAfter(_hora(t))).firstOrNull),
            ]);
          },
        ),
      );

  Widget _tarjeta(BuildContext context, Fila t, Fila? siguiente) {
    final e = n.estado, tt = Theme.of(context).textTheme, cuenta = t['por_revisar'] != true, cerrado = t['estado'] == 'cerrado';
    final puedeAnular = e.rol == 'dueno' || !cerrado; // RN-14
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${e.nombre(t['conductor_id'])} · ${e.placa(t['vehiculo_id'])}', style: tt.titleMedium),
          const SizedBox(height: 4),
          Text('Empezó: ${horaCorta(_hora(t))}, con ${miles(t['km_inicio'] as int)} km'),
          Text(cerrado ? 'Terminó: ${horaCorta(DateTime.parse(t['cerrado_en'] as String))}' : 'Terminó: falta liquidarlo'),
          Text('Cuota ${pesos(e.cuotaEfectiva(t))} · ${cuenta ? cerrado ? 'cuenta' : 'cuenta al liquidarlo' : 'todavía no cuenta'}'),
          const SizedBox(height: 12),
          if (siguiente != null) ...[
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HoraFinal(n, t, siguiente)));
                if (context.mounted) _listo(context);
              },
              child: Text(cerrado ? 'Corregir a qué hora terminó' : 'Decir a qué hora terminó', textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
          ],
          if (puedeAnular)
            OutlinedButton(onPressed: () => _anular(context, t), child: const Text('Anular este turno'))
          else
            const Text('Ya está cerrado: solo el dueño lo puede anular.'),
        ]),
      ),
    );
  }
}

/// Pone o corrige el cierre de [turno]. Propone el momento en que empezó [siguiente].
class HoraFinal extends StatefulWidget {
  const HoraFinal(this.n, this.turno, this.siguiente, {super.key});
  final Nucleo n;
  final Fila turno, siguiente;
  @override
  State<HoraFinal> createState() => _HoraFinalState();
}

class _HoraFinalState extends State<HoraFinal> {
  late DateTime _fin = _hora(widget.siguiente);
  late final _km = TextEditingController(text: switch (_kmPropuesto) { final int v => miles(v), _ => '' });
  String? _error;
  Estado get e => widget.n.estado;
  Fila get t => widget.turno;

  int? get _kmPropuesto => widget.siguiente['vehiculo_id'] == t['vehiculo_id']
      ? widget.siguiente['km_inicio'] as int
      : e.cierres(t['id']).firstOrNull?['km_fin'] as int?;

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  Future<void> _elegir() async {
    final b = enBogota(_fin), desde = enBogota(_hora(t)), hoy = enBogota(DateTime.now());
    DateTime dia(DateTime x) => DateTime(x.year, x.month, x.day);
    final d = await showDatePicker(context: context, initialDate: dia(b), firstDate: dia(desde), lastDate: dia(hoy));
    if (d == null || !mounted) return;
    final h = await showTimePicker(context: context, initialTime: TimeOfDay(hour: b.hour, minute: b.minute));
    if (h != null) setState(() { _fin = desdeBogota(d.year, d.month, d.day, h.hour, h.minute); _error = null; });
  }

  void _guardar() {
    final km = numero(_km.text), inicioOtro = _hora(widget.siguiente);
    final problema = switch (null) {
      _ when !_fin.isAfter(_hora(t)) => 'Tiene que ser después de ${horaCorta(_hora(t))}, cuando empezó.',
      _ when _fin.isAfter(DateTime.now()) => 'Esa hora todavía no ha llegado.',
      _ when _fin.subtract(const Duration(minutes: 30)).isAfter(inicioOtro) =>
        'A esa hora ya había empezado el otro turno (${horaCorta(inicioOtro)}) y se seguirían cruzando. Si es correcto, vuelva y anule el otro.',
      _ when km == null => 'Escriba el kilometraje con que terminó.',
      _ when km < (t['km_inicio'] as int) => 'Es menor que el de salida (${miles(t['km_inicio'] as int)}).',
      _ => null,
    };
    if (problema != null) return setState(() => _error = problema);
    // Primero los que no contaban: si se anula antes el que cuenta, otro toma su lugar (RN-17).
    final anteriores = e.cierres(t['id'])..sort((a, b) => (a['por_revisar'] == true ? 0 : 1) - (b['por_revisar'] == true ? 0 : 1));
    widget.n.registrar([
      for (final c in anteriores) (tabla: 'cierres', operacion: 'anular', id: c['id'] as String, datos: {'motivo_anulacion': 'Hora corregida por un cruce'}),
      (tabla: 'cierres', operacion: 'insert', id: null, datos: {'turno_id': t['id'], 'cerrado_en': _fin.toUtc().toIso8601String(), 'km_fin': km}),
    ]);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('A qué hora terminó')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('${e.nombre(t['conductor_id'])} · ${e.placa(t['vehiculo_id'])}', style: Theme.of(context).textTheme.titleLarge),
          Text('Empezó: ${horaCorta(_hora(t))}'),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Terminó'),
            subtitle: Text(horaCorta(_fin)),
            trailing: const Icon(Icons.edit),
            onTap: _elegir,
          ),
          const SizedBox(height: 8),
          CampoNumero(_km, 'Kilometraje', ayuda: 'Salió con ${miles(t['km_inicio'] as int)}'),
          const SizedBox(height: 16),
          Text('Su cuota de ${pesos(e.cuotaEfectiva(t))} queda en su cuenta. Lo que entregó y no está anotado, regístrelo como abono en Quién debe.'),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: const Text('Guardar')),
        ]),
      );
}
