import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import 'inicio.dart';
import 'turnos.dart';

class TextoError extends StatelessWidget {
  const TextoError(this.texto, {super.key});
  final String? texto;
  @override
  Widget build(BuildContext context) => texto == null
      ? const SizedBox()
      : Padding(padding: const EdgeInsets.only(top: 16), child: Text(texto!, style: TextStyle(color: Theme.of(context).colorScheme.error)));
}

/// Un botón que muestra una fecha y la deja cambiar.
class BotonFecha extends StatelessWidget {
  const BotonFecha(this.etiqueta, this.fecha, this.alElegir, {super.key, this.futura = false});
  final String etiqueta;
  final String? fecha;
  final bool futura;
  final ValueChanged<String> alElegir;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        icon: const Icon(Icons.calendar_today),
        label: Text(fecha == null ? etiqueta : '$etiqueta: ${fecha == fechaBogota(DateTime.now()) ? 'hoy' : fechaLarga(fecha!)}'),
        onPressed: () async {
          final hoy = DateTime.parse(fechaBogota(DateTime.now())), desde = DateTime(hoy.year - 5), hasta = futura ? DateTime(hoy.year + 6) : hoy;
          // Una fecha guardada fuera del rango cerraría la app: se abre en el borde más cercano.
          final inicial = fecha == null ? hoy : DateTime.parse(fecha!);
          final d = await showDatePicker(
            context: context,
            initialDate: inicial.isBefore(desde) ? desde : inicial.isAfter(hasta) ? hasta : inicial,
            firstDate: desde,
            lastDate: hasta,
          );
          if (d != null) alElegir(d.toIso8601String().substring(0, 10));
        },
      );
}

/// Los taxis para los que esta persona puede anotar algo.
List<Fila> taxisPropios(Nucleo n) => [for (final v in n.estado.taxis) if (!n.estado.esConductor || n.estado.puedeTomar(v['id'], n.yo)) v];

class ElegirTaxi extends StatelessWidget {
  const ElegirTaxi(this.n, this.taxi, this.alElegir, {super.key});
  final Nucleo n;
  final String? taxi;
  final ValueChanged<String?> alElegir;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        initialValue: taxi,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Taxi'),
        items: [for (final v in taxisPropios(n)) DropdownMenuItem(value: v['id'] as String, child: Text(placaBonita(v['placa'] as String)))],
        onChanged: alElegir,
      );
}

/// Un gasto del taxi. El precio es obligatorio (RN-28).
/// Con [mantenimiento] lo marca hecho; con [falla] la cierra.
class AnotarGasto extends StatefulWidget {
  const AnotarGasto(this.n, {super.key, this.taxi, this.mantenimiento, this.falla});
  final Nucleo n;
  final String? taxi;
  final Fila? mantenimiento, falla;
  @override
  State<AnotarGasto> createState() => _AnotarGastoState();
}

class _AnotarGastoState extends State<AnotarGasto> {
  static const _delConductor = {'repuesto', 'taller', 'llantas', 'lavado', 'parqueadero', 'otro'};
  final _valor = TextEditingController(), _km = TextEditingController();
  late final _que = TextEditingController(text: widget.falla == null ? '' : 'Arreglo: ${widget.falla!['descripcion']}');
  String _taller = '';
  late String? _taxi = widget.taxi ?? (taxisPropios(widget.n).length == 1 ? taxisPropios(widget.n).first['id'] as String : null);
  late String? _mantenimiento = widget.mantenimiento?['id'] as String?;
  late String? _categoria = widget.mantenimiento != null || widget.falla != null ? 'taller' : null;
  late String? _pago = e.esConductor ? widget.n.yo : null;
  String _fecha = fechaBogota(DateTime.now());
  bool _gratis = false;
  String? _error;
  Estado get e => widget.n.estado;
  bool get _fijo => widget.mantenimiento != null || widget.falla != null;

  @override
  void initState() {
    super.initState();
    if (widget.mantenimiento != null) _ponerKm();
  }

  void _ponerKm() {
    final km = e.fila('vehiculos', _taxi)?['km_actual'] as int? ?? 0;
    _km.text = km == 0 ? '' : miles(km);
  }

  @override
  void dispose() {
    for (final c in [_valor, _km, _que]) {
      c.dispose();
    }
    super.dispose();
  }

  void _guardar() {
    final valor = numero(_valor.text) ?? 0, que = _que.text.trim(), km = numero(_km.text);
    final porKm = e.fila('mantenimientos', _mantenimiento)?['cada_km'] != null;
    final problema = switch (null) {
      _ when _taxi == null => 'Elija el taxi.',
      _ when _gratis => null,
      _ when _categoria == null => 'Elija qué tipo de gasto es.',
      _ when _mantenimiento == null && que.isEmpty && {'repuesto', 'taller', 'otro'}.contains(_categoria) => 'Escriba qué se hizo o qué se compró.',
      _ when valor <= 0 => 'Escriba el precio. Sin precio no se puede guardar.',
      _ when porKm && km == null => 'Escriba el kilometraje: desde ahí se cuenta el próximo.',
      _ => null,
    };
    if (problema != null) return setState(() => _error = problema);
    widget.n.registrar([
      if (!_gratis)
        (tabla: 'gastos', operacion: 'insert', id: null, datos: {
          'vehiculo_id': _taxi, 'conductor_id': _pago, 'categoria': _categoria, 'valor_cop': valor, 'fecha': _fecha,
          'descripcion': que.isEmpty ? null : que, 'mantenimiento_id': _mantenimiento, 'km': km, 'taller': _taller.trim().isEmpty ? null : _taller.trim(),
        }),
      if (widget.falla != null) (tabla: 'novedades', operacion: 'cerrar', id: widget.falla!['id'] as String, datos: {'hasta': ahora()}),
    ]);
    avisar(context, widget.falla != null ? 'Falla arreglada' : e.esConductor ? 'Gasto guardado. Falta que lo aprueben' : 'Gasto guardado');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final plan = _taxi == null || _fijo || _categoria != 'taller' ? <Fila>[] : e.mantenimientos(_taxi);
    final mecanico = {'repuesto', 'taller', 'llantas'}.contains(_categoria);
    const hueco = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(title: Text(widget.falla != null ? 'Ya se arregló' : widget.mantenimiento?['nombre'] as String? ?? 'Gasto del taxi')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_fijo)
          Text(widget.falla == null ? e.placa(_taxi) : '${e.placa(_taxi)} · ${widget.falla!['descripcion']}', style: Theme.of(context).textTheme.titleLarge)
        else
          ElegirTaxi(widget.n, _taxi, (v) => setState(() { _taxi = v; _mantenimiento = null; })),
        hueco,
        if (widget.falla != null) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('No costó nada'), subtitle: const Text('Garantía, o lo arreglaron ustedes'), value: _gratis, onChanged: (v) => setState(() { _gratis = v; _error = null; })),
        if (!_gratis) ...[
          if (!_fijo) ...[
            DropdownButtonFormField<String>(
              initialValue: _categoria,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tipo de gasto'),
              items: [for (final c in categorias.entries) if (!e.esConductor || _delConductor.contains(c.key)) DropdownMenuItem(value: c.key, child: Text(c.value))],
              onChanged: (v) => setState(() { _categoria = v; _mantenimiento = null; }),
            ),
            hueco,
          ],
          if (plan.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              key: ValueKey(_taxi),
              initialValue: _mantenimiento,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Qué mantenimiento'),
              items: [
                for (final m in plan) DropdownMenuItem(value: m['id'] as String, child: Text(m['nombre'] as String)),
                const DropdownMenuItem(value: null, child: Text('Otro arreglo')),
              ],
              onChanged: (v) => setState(() { _mantenimiento = v; if (v != null) _ponerKm(); }),
            ),
            hueco,
          ],
          if (_mantenimiento == null) ...[
            TextField(
              controller: _que,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              decoration: InputDecoration(labelText: mecanico || _categoria == 'otro' ? 'Qué se hizo o se compró' : 'Detalle (opcional)'),
            ),
            hueco,
          ],
          CampoNumero(_valor, 'Precio', dinero: true, foco: _fijo, ayuda: 'Obligatorio: lo que se pagó en total'),
          hueco,
          if (mecanico) ...[
            Autocomplete<String>(
              optionsBuilder: (t) => e.talleres.where((x) => x.toLowerCase().contains(t.text.toLowerCase())),
              onSelected: (v) => _taller = v,
              fieldViewBuilder: (_, c, foco, _) => TextField(
                controller: c, focusNode: foco, maxLength: 80, textCapitalization: TextCapitalization.words,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                onChanged: (v) => _taller = v,
                decoration: const InputDecoration(labelText: 'Taller o almacén (opcional)'),
              ),
            ),
            hueco,
            CampoNumero(_km, 'Kilometraje', ayuda: _mantenimiento == null ? 'Opcional' : 'Desde aquí se cuenta el próximo'),
            hueco,
          ],
          if (e.esConductor)
            const Text('Lo pagó usted. El dueño ve este gasto y, cuando lo aprueben, se descuenta de lo que debe.')
          else if (_taxi != null)
            DropdownButtonFormField<String?>(
              key: ValueKey('pago$_taxi'),
              initialValue: _pago,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Quién lo pagó', helperText: 'Si fue el conductor, se le descuenta de lo que debe', helperMaxLines: 2),
              items: [
                const DropdownMenuItem(value: null, child: Text('La empresa')),
                for (final u in e.conductores) if (u['rol'] != 'dueno' && u['activo'] != false) DropdownMenuItem(value: u['id'] as String, child: Text(u['nombre'] as String)),
              ],
              onChanged: (v) => _pago = v,
            ),
          hueco,
          BotonFecha('Fecha', _fecha, (v) => setState(() => _fecha = v)),
        ],
        TextoError(_error),
        const SizedBox(height: 24),
        FilledButton(onPressed: _guardar, child: const Text('Guardar')),
      ]),
    );
  }
}

class ReportarFalla extends StatefulWidget {
  const ReportarFalla(this.n, {super.key, this.taxi});
  final Nucleo n;
  final String? taxi;
  @override
  State<ReportarFalla> createState() => _ReportarFallaState();
}

class _ReportarFallaState extends State<ReportarFalla> {
  final _que = TextEditingController();
  late String? _taxi = widget.taxi ?? (taxisPropios(widget.n).length == 1 ? taxisPropios(widget.n).first['id'] as String : null);
  bool _parado = false;
  String? _error;

  @override
  void dispose() {
    _que.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_taxi == null) return setState(() => _error = 'Elija el taxi.');
    if (_que.text.trim().isEmpty) return setState(() => _error = 'Escriba qué le pasa al taxi.');
    widget.n.registrar([
      (tabla: 'novedades', operacion: 'insert', id: null, datos: {'vehiculo_id': _taxi, 'descripcion': _que.text.trim(), 'parado': _parado, 'desde': ahora()}),
    ]);
    avisar(context, 'Falla guardada');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reportar una falla')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ElegirTaxi(widget.n, _taxi, (v) => setState(() => _taxi = v)),
          const SizedBox(height: 16),
          TextField(
            controller: _que, maxLength: 200, maxLines: 3, minLines: 1, textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Qué le pasa', helperText: 'Por ejemplo: suena al frenar'),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('No puede trabajar así'), value: _parado, onChanged: (v) => setState(() => _parado = v)),
          TextoError(_error),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: const Text('Guardar')),
        ]),
      );
}
