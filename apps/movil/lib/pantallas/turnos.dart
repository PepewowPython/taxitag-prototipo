import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import '../tema.dart';
import 'ajustes.dart';
import 'cruces.dart';
import 'cuentas.dart';
import 'gastos.dart';
import 'inicio.dart';
import 'perfil.dart';
import 'taxis.dart';

/// Escribe los miles con punto mientras se teclea: 80000 → 80.000. Sin centavos ni ceros a la izquierda, y hasta 999.999.999.
class Miles extends TextInputFormatter {
  static const _maximo = 9;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    var texto = nuevo.text, cursor = nuevo.selection.isValid ? nuevo.selection.end.clamp(0, texto.length) : texto.length;
    // Los puntos los pone la app. Una coma o un punto tecleados serían centavos, que en pesos no se usan: «20000,50» no puede volverse 2.000.050.
    if (nuevo.selection.isCollapsed && cursor > 0 && texto.length == viejo.text.length + 1 && ',.'.contains(texto[cursor - 1])) return viejo;
    // Borrar un punto borra el número de antes, como se espera.
    if (nuevo.selection.isCollapsed && texto.length + 1 == viejo.text.length && cursor > 0 && cursor < viejo.text.length && viejo.text[cursor] == '.') {
      texto = texto.substring(0, cursor - 1) + texto.substring(cursor);
      cursor--;
    }
    final d = texto.replaceFirst(RegExp(r',\d{1,2}\s*$'), '').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (d.length > _maximo) return viejo;
    final t = d.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
    // El cursor queda con los mismos números a su derecha, aunque se corrija en la mitad.
    var derecha = texto.substring(cursor).replaceAll(RegExp(r'\D'), '').length, pos = t.length;
    while (derecha > 0 && pos > 0) {
      if (t[--pos] != '.') derecha--;
    }
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: pos));
  }
}

String miles(int v) => pesos(v).substring(1);

/// Un kilometraje raro casi siempre es un número de más o de menos. Se pregunta antes de guardarlo.
Future<bool> kmRaro(BuildContext context, String texto) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿El kilometraje está bien?'),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Revisar')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sí, está bien')),
        ],
      ),
    ) ??
    false;

class CampoNumero extends StatelessWidget {
  const CampoNumero(this.c, this.etiqueta, {super.key, this.dinero = false, this.ayuda, this.foco = false, this.alCambiar});
  final TextEditingController c;
  final String etiqueta;
  final String? ayuda;
  final bool dinero, foco;
  final VoidCallback? alCambiar;

  @override
  Widget build(BuildContext context) => TextField(
        controller: c,
        autofocus: foco,
        keyboardType: TextInputType.number,
        inputFormatters: [Miles()],
        onChanged: (_) => alCambiar?.call(),
        decoration: InputDecoration(labelText: etiqueta, prefixText: dinero ? '\$ ' : null, suffixText: dinero ? null : 'km', helperText: ayuda, helperMaxLines: 3),
      );
}

class Hoy extends StatelessWidget {
  const Hoy(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) {
    final e = n.estado, dinero = e.porConfirmar, turnos = e.turnosPorAtender, gastos = e.gastosPorAprobar;
    final necesitan = [for (final v in e.taxis) (v: v, a: e.asuntos(v['id']))].where((x) => x.a.isNotEmpty).toList()
      ..sort((a, b) => b.a.first.nivel.compareTo(a.a.first.nivel));
    final titulo = Theme.of(context).textTheme.titleMedium;
    final ocupados = e.taxis.where((v) => e.turnoAbierto(vehiculo: v['id']) != null).length;
    return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
      if (dinero.isNotEmpty || turnos.isNotEmpty || gastos.isNotEmpty || necesitan.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Por atender', style: titulo)),
        if (dinero.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.payments),
            title: Text(dinero.length == 1 ? '1 pago por confirmar' : '${dinero.length} pagos por confirmar'),
            subtitle: Text(pesos(dinero.fold(0, (s, m) => s + (m['valor_cop'] as int)))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, PorConfirmar(n)),
          ),
        for (final t in turnos)
          ListTile(
            leading: const Icon(Icons.warning_amber),
            title: Text('${e.placa(t['vehiculo_id'])} · ${e.nombre(t['conductor_id'])}'),
            subtitle: Text(t['por_revisar'] == true
                ? 'Se cruza con otro turno y todavía no cuenta.'
                : 'Lleva más de 24 horas sin liquidar.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, t['por_revisar'] == true ? ResolverCruce(n, t['id'] as String) : Liquidar(n, t['id'] as String)),
          ),
        if (gastos.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.build),
            title: Text(gastos.length == 1 ? '1 gasto por aprobar' : '${gastos.length} gastos por aprobar'),
            subtitle: Text(pesos(gastos.fold(0, (s, g) => s + (g['valor_cop'] as int)))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, PorConfirmar(n)),
          ),
        // Un renglón por taxi, para que muchos papeles no tapen lo de hoy.
        for (final x in necesitan)
          ListTile(
            leading: Icon(x.a.first.nivel >= 2 ? Icons.error_outline : Icons.event, color: x.a.first.nivel >= 2 ? Theme.of(context).colorScheme.error : null),
            title: Text(placaBonita(x.v['placa'] as String)),
            subtitle: Text('${x.a.first.texto}${x.a.length == 1 ? '' : '\ny ${x.a.length - 1} más'}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, FichaTaxi(n, x.v['id'] as String)),
          ),
        const Divider(),
      ],
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(e.taxis.isEmpty ? 'Taxis' : '$ocupados en la calle · ${e.taxis.length - ocupados} ${e.taxis.length - ocupados == 1 ? 'libre' : 'libres'}', style: titulo)),
      if (e.taxis.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
            const Text('Todavía no hay taxis. Si ya los agregó en otro celular, deslice hacia abajo para descargarlos.'),
            FilledButton(onPressed: () => ir(context, DatosTaxi(n)), child: const Text('Agregar taxi')),
          ]),
        ),
      for (final v in e.taxis)
        if (e.turnoAbierto(vehiculo: v['id']) case final t)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: t == null ? Theme.of(context).colorScheme.surfaceContainerHighest : Colores.marca,
              foregroundColor: t == null ? Theme.of(context).colorScheme.onSurfaceVariant : Colores.noche,
              child: Icon(t == null ? Icons.key : Icons.local_taxi),
            ),
            title: Text(placaBonita(v['placa'] as String), style: titulo),
            subtitle: Text(t == null ? 'Libre' : '${e.nombre(t['conductor_id'])}\nDesde ${horaCorta(DateTime.parse(t['abierto_en'] as String))}'),
            trailing: Text(t == null ? 'Entregar' : 'Liquidar', style: Theme.of(context).textTheme.labelLarge),
            onTap: () => ir(context, t == null ? Entregar(n, v['id'] as String) : Liquidar(n, t['id'] as String)),
          ),
    ]);
  }
}

class MiTurno extends StatelessWidget {
  const MiTurno(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) {
    final e = n.estado, t = e.turnoDe(n.yo), tt = Theme.of(context).textTheme;
    final mios = [for (final v in e.taxis) if (e.rol == 'dueno' || e.puedeTomar(v['id'], n.yo)) v];
    return ListView(padding: const EdgeInsets.all(16), children: [
      TextoSaldo(e.saldo(n.yo), propio: true),
      const SizedBox(height: 24),
      if (t != null) ...[
        Text('Tiene el ${e.placa(t['vehiculo_id'])}', style: tt.titleLarge),
        Text('Desde ${horaCorta(DateTime.parse(t['abierto_en'] as String))} · cuota ${pesos(e.cuotaEfectiva(t))}'),
        if (t['por_revisar'] == true)
          Text('Se cruza con otro turno. Puede liquidarlo igual; ${e.esConductor ? 'el administrador revisa' : 'revise'} cuál cuenta.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => ir(context, Liquidar(n, t['id'] as String)), child: const Text('Liquidar')),
      ] else if (mios.isEmpty)
        const Text('No tiene taxis asignados. Pida al administrador que le asigne uno.')
      else ...[
        Text('¿Qué taxi recibe?', style: tt.titleLarge),
        const SizedBox(height: 8),
        for (final v in mios)
          if (e.turnoAbierto(vehiculo: v['id']) case final otro)
            Card(
              child: ListTile(
                leading: const Icon(Icons.local_taxi),
                title: Text(placaBonita(v['placa'] as String), style: Theme.of(context).textTheme.titleMedium),
                // El conductor no ve los turnos de otros: eso lo revisa el servidor.
                subtitle: Text(otro == null ? [v['marca'], v['linea']].nonNulls.join(' ') : 'Lo tiene ${e.nombre(otro['conductor_id'])}'),
                enabled: otro == null,
                trailing: otro == null ? const Icon(Icons.chevron_right) : null,
                onTap: () => ir(context, Entregar(n, v['id'] as String, conductor: n.yo)),
              ),
            ),
      ],
      if (mios.isNotEmpty || t != null) ...[
        const SizedBox(height: 24),
        TarjetaMeta(n),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: () => ir(context, AnotarGasto(n, taxi: t?['vehiculo_id'] as String?)), icon: const Icon(Icons.build), label: const Text('Anotar gasto del taxi')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => ir(context, ReportarFalla(n, taxi: t?['vehiculo_id'] as String?)), icon: const Icon(Icons.report_problem), label: const Text('Reportar una falla')),
      ],
    ]);
  }
}

/// Abre un turno. Con [conductor] fijo, es quien recibe el taxi en su propio celular.
class Entregar extends StatefulWidget {
  const Entregar(this.n, this.vehiculo, {super.key, this.conductor});
  final Nucleo n;
  final String vehiculo;
  final String? conductor;
  @override
  State<Entregar> createState() => _EntregarState();
}

class _EntregarState extends State<Entregar> {
  final _km = TextEditingController(), _cuota = TextEditingController();
  String? _conductor, _error;
  Estado get e => widget.n.estado;
  int? get _tarifa => e.tarifa(widget.vehiculo, fechaBogota(DateTime.now()));
  // Los turnos del dueño nacen sin cuota: no se debe a sí mismo.
  int? get _propuesta => e.fila('usuarios', _conductor)?['rol'] == 'dueno' ? 0 : _tarifa;

  @override
  void initState() {
    super.initState();
    final lista = e.habilitados(widget.vehiculo).map((u) => u['id']);
    final habitual = e.conductorHabitual(widget.vehiculo);
    _conductor = widget.conductor ?? (lista.contains(habitual) ? habitual : lista.firstOrNull) as String?;
    _cuota.text = _propuesta == null ? '' : miles(_propuesta!);
  }

  @override
  void dispose() {
    _km.dispose();
    _cuota.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final km = numero(_km.text), cuota = e.esConductor ? _propuesta : numero(_cuota.text), ultimo = _ultimo;
    final otro = e.turnoDe(_conductor), enLaCalle = e.turnoAbierto(vehiculo: widget.vehiculo);
    final problema = switch (null) {
      _ when _conductor == null => 'Elija quién recibe el taxi.',
      // Otro celular pudo entregarlo mientras esta pantalla estaba abierta.
      _ when enLaCalle != null => 'El ${e.placa(widget.vehiculo)} ya lo tiene ${e.nombre(enLaCalle['conductor_id'])}. Liquide ese turno primero.',
      _ when km == null => 'Escriba el kilometraje del tablero.',
      _ when cuota == null => e.esConductor ? 'Este taxi no tiene cuota. Pida al dueño que la ponga.' : 'Escriba la cuota.',
      _ when otro != null => '${e.nombre(_conductor)} todavía tiene el ${e.placa(otro['vehiculo_id'])}. Liquide ese turno primero.',
      _ => null,
    };
    if (problema != null) return setState(() => _error = problema);
    final raro = ultimo == 0
        ? null
        : km! < ultimo
            ? 'Es menor que el último que se anotó (${miles(ultimo)}). Si el tablero marca eso, guárdelo así.'
            : km - ultimo > 5000 ? 'Son ${miles(km - ultimo)} km más que el último que se anotó (${miles(ultimo)}).' : null;
    if (raro != null && !await kmRaro(context, raro)) return;
    if (!mounted) return;
    widget.n.registrar([
      (tabla: 'turnos', operacion: 'insert', id: null, datos: {
        'vehiculo_id': widget.vehiculo, 'conductor_id': _conductor, 'abierto_en': ahora(), 'km_inicio': km,
        // Al conductor se la pone el servidor (RN-03).
        if (!e.esConductor) 'cuota_cop': cuota,
      }),
    ]);
    avisar(context, widget.conductor == null ? 'Taxi entregado' : 'Turno abierto');
    Navigator.of(context).pop();
  }

  int get _ultimo => e.fila('vehiculos', widget.vehiculo)?['km_actual'] as int? ?? 0;

  @override
  Widget build(BuildContext context) {
    final propio = widget.conductor != null, ultimo = _ultimo, parado = e.fallas(widget.vehiculo).where((f) => f['parado'] == true).firstOrNull;
    final enLaCalle = e.turnoAbierto(vehiculo: widget.vehiculo);
    return Scaffold(
      appBar: AppBar(title: Text('${propio ? 'Recibir' : 'Entregar'} ${e.placa(widget.vehiculo)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!propio) ...[
          DropdownButtonFormField<String>(
            initialValue: _conductor,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Quién lo recibe',
              helperText: e.habilitados(widget.vehiculo).isEmpty ? 'Nadie puede tomar este taxi todavía. Dígalo en Ajustes, Taxis.' : null,
              helperMaxLines: 3,
            ),
            items: [for (final u in e.habilitados(widget.vehiculo)) DropdownMenuItem(value: u['id'] as String, child: Text(u['nombre'] as String))],
            onChanged: (v) => setState(() {
              _conductor = v;
              _cuota.text = _propuesta == null ? '' : miles(_propuesta!);
            }),
          ),
          const SizedBox(height: 16),
        ],
        // Se dice antes de llenar nada, no solo al tocar el botón.
        if (enLaCalle != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('Lo tiene ${e.nombre(enLaCalle['conductor_id'])} (desde ${horaCorta(DateTime.parse(enLaCalle['abierto_en'] as String))}). Liquide ese turno antes de entregarlo otra vez.',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (parado != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('Está reportado como parado: ${parado['descripcion']}. Si ya se arregló, márquelo en la ficha del taxi.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        CampoNumero(_km, 'Kilometraje', foco: true, ayuda: ultimo > 0 ? 'El último fue ${miles(ultimo)}' : null),
        const SizedBox(height: 16),
        if (e.esConductor) Text('Cuota: ${_propuesta == null ? 'sin definir' : pesos(_propuesta!)}') else CampoNumero(_cuota, 'Cuota', dinero: true),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 24),
        FilledButton(onPressed: enLaCalle == null ? _guardar : null, child: Text(propio ? 'Recibí el taxi' : 'Entregar')),
      ]),
    );
  }
}

class Liquidar extends StatefulWidget {
  const Liquidar(this.n, this.turno, {super.key});
  final Nucleo n;
  final String turno;
  @override
  State<Liquidar> createState() => _LiquidarState();
}

const medios = {'efectivo': 'Efectivo', 'nequi': 'Nequi', 'daviplata': 'Daviplata', 'transferencia': 'Transferencia', 'otro': 'Otro'};

class _LiquidarState extends State<Liquidar> {
  final _km = TextEditingController(), _valor = TextEditingController();
  late final Fila _turno = widget.n.estado.fila('turnos', widget.turno)!;
  late final int _cuota = e.cuotaEfectiva(_turno);
  String _medio = 'efectivo';
  String? _error;
  Estado get e => widget.n.estado;

  @override
  void initState() {
    super.initState();
    _valor.text = miles(_cuota);
  }

  @override
  void dispose() {
    _km.dispose();
    _valor.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final km = numero(_km.text), valor = numero(_valor.text), inicio = _turno['km_inicio'] as int;
    if (km == null) return setState(() => _error = 'Escriba el kilometraje del tablero.');
    if (valor == null) return setState(() => _error = 'Escriba cuánto entregó. Si no entregó nada, ponga 0.');
    // El otro celular pudo cerrarlo mientras esta pantalla estaba abierta.
    if (e.fila('turnos', widget.turno)?['estado'] != 'abierto') return setState(() => _error = 'Este turno ya no está abierto.');
    if (km - inicio > 1000 && !await kmRaro(context, 'Serían ${miles(km - inicio)} km en un solo turno. Salió con ${miles(inicio)}.')) return;
    if (!mounted || e.fila('turnos', widget.turno)?['estado'] != 'abierto') return;
    final hora = ahora();
    widget.n.registrar([
      (tabla: 'cierres', operacion: 'insert', id: null, datos: {'turno_id': widget.turno, 'cerrado_en': hora, 'km_fin': km}),
      if (valor > 0)
        (tabla: 'movimientos', operacion: 'insert', id: null, datos: {
          'conductor_id': _turno['conductor_id'], 'turno_id': widget.turno, 'tipo': 'entrega', 'medio': _medio, 'valor_cop': valor, 'hecho_en': hora,
        }),
    ]);
    avisar(context, 'Turno liquidado');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final km = numero(_km.text), inicio = _turno['km_inicio'] as int, valor = numero(_valor.text) ?? 0;
    final conductor = _turno['conductor_id'] as String, antes = e.saldo(conductor);
    final queda = antes.saldo + antes.porConfirmar + _cuota - valor;
    final propio = conductor == widget.n.yo;
    return Scaffold(
      appBar: AppBar(title: Text('Liquidar ${e.placa(_turno['vehiculo_id'])}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(e.nombre(conductor), style: Theme.of(context).textTheme.titleLarge),
        Text('Desde ${horaCorta(DateTime.parse(_turno['abierto_en'] as String))} · cuota ${pesos(_cuota)}'),
        const SizedBox(height: 16),
        CampoNumero(_km, 'Kilometraje', foco: true, alCambiar: () => setState(() {}),
            ayuda: km == null
                ? 'Salió con ${miles(inicio)}'
                : km < inicio ? 'Es menor que el de salida (${miles(inicio)}). Revíselo; si lo guarda así, queda por revisar.' : 'Recorrió ${miles(km - inicio)} km'),
        const SizedBox(height: 16),
        CampoNumero(_valor, 'Entrega', dinero: true, alCambiar: () => setState(() {})),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _medio,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Cómo pagó'),
          items: [for (final m in medios.entries) DropdownMenuItem(value: m.key, child: Text(m.value))],
          onChanged: (v) => _medio = v!,
        ),
        const SizedBox(height: 16),
        Text(
          queda > 0 ? 'Queda debiendo ${pesos(queda)}' : queda < 0 ? 'Queda a favor ${pesos(-queda)}' : 'Queda a paz y salvo',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (antes.saldo + antes.porConfirmar != 0) Text('Incluye ${pesos(antes.saldo + antes.porConfirmar)} de antes.'),
        if (propio && e.rol != 'dueno' && valor > 0) const Text('La entrega queda por confirmar hasta que la reciban.'),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 24),
        FilledButton(onPressed: _guardar, child: const Text('Liquidar')),
      ]),
    );
  }
}
