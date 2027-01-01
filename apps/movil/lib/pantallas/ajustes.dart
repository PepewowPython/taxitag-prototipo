import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import 'inicio.dart';
import 'turnos.dart';

const _roles = {'conductor': 'Conductor', 'administrador': 'Administrador', 'dueno': 'Dueño'};

/// Taxis y personas de la empresa. Solo para el dueño y el administrador.
class Ajustes extends StatelessWidget {
  const Ajustes(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ajustes')),
        body: ListView(children: [
          ListTile(
            leading: const Icon(Icons.local_taxi),
            title: const Text('Taxis'),
            subtitle: const Text('Cuota y quién los puede tomar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, Taxis(n)),
          ),
          ListTile(
            leading: const Icon(Icons.group),
            title: const Text('Personas'),
            subtitle: Text(n.estado.rol == 'dueno' ? 'Conductores y administradores' : 'Conductores'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, Personas(n)),
          ),
        ]),
      );
}

/// Una lista con su botón de agregar abajo y los desactivados al final.
class _Lista extends StatelessWidget {
  const _Lista({required this.n, required this.titulo, required this.agregar, required this.alAgregar, required this.vacio, required this.filas, required this.fila});
  final Nucleo n;
  final String titulo, agregar, vacio;
  final VoidCallback alAgregar;
  final List<Fila> Function(Estado) filas;
  final Widget Function(Fila) fila;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titulo)),
        body: ListenableBuilder(
          listenable: n,
          builder: (_, _) {
            if (!n.dentro) return const SizedBox();
            final todas = filas(n.estado), inactivas = [for (final f in todas) if (f['activo'] == false) f];
            return ListView(children: [
              if (todas.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(vacio)),
              for (final f in todas) if (f['activo'] != false) fila(f),
              if (inactivas.isNotEmpty) ...[const _Titulo('Desactivados'), for (final f in inactivas) fila(f)],
            ]);
          },
        ),
        bottomNavigationBar: SafeArea(minimum: const EdgeInsets.all(16), child: FilledButton(onPressed: alAgregar, child: Text(agregar))),
      );
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 24, 16, 4), child: Semantics(header: true, child: Text(texto, style: Theme.of(context).textTheme.titleMedium)));
}

class _Error extends StatelessWidget {
  const _Error(this.texto);
  final String? texto;
  @override
  Widget build(BuildContext context) => texto == null
      ? const SizedBox()
      : Padding(padding: const EdgeInsets.only(top: 16), child: Text(texto!, style: TextStyle(color: Theme.of(context).colorScheme.error)));
}

Future<bool> _preguntar(BuildContext context, String titulo, String texto, String si) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(si)),
        ],
      ),
    ) ??
    false;

/// Quién puede tomar un taxi. Cada interruptor se guarda al tocarlo.
void _habilitar(Nucleo n, String vehiculo, String conductor, bool si) {
  if (si) {
    n.registrar([(tabla: 'habilitaciones', operacion: 'insert', id: null, datos: {'vehiculo_id': vehiculo, 'conductor_id': conductor, 'desde': ahora()})]);
  } else {
    n.registrar([
      for (final h in n.estado.filas('habilitaciones'))
        if (h['vehiculo_id'] == vehiculo && h['conductor_id'] == conductor && h['hasta'] == null)
          (tabla: 'habilitaciones', operacion: 'cerrar', id: h['id'] as String, datos: {'hasta': ahora()}),
    ]);
  }
}

// ---------------------------------------------------------------- Taxis

class Taxis extends StatelessWidget {
  const Taxis(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) => _Lista(
        n: n,
        titulo: 'Taxis',
        agregar: 'Agregar taxi',
        alAgregar: () => ir(context, DatosTaxi(n)),
        vacio: 'Todavía no hay taxis. Agregue el primero.',
        filas: (e) => e.filas('vehiculos').toList()..sort((a, b) => (a['placa'] as String).compareTo(b['placa'] as String)),
        fila: (v) {
          final e = n.estado, cuota = e.tarifa(v['id'], fechaBogota(DateTime.now())), c = e.habilitados(v['id']).length;
          return ListTile(
            leading: const Icon(Icons.local_taxi),
            title: Text(placaBonita(v['placa'] as String), style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text('${cuota == null ? 'Sin cuota' : 'Cuota ${pesos(cuota)}'} · ${c == 0 ? 'nadie lo puede tomar' : c == 1 ? '1 persona' : '$c personas'}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ir(context, Taxi(n, v['id'] as String)),
          );
        },
      );
}

class Taxi extends StatelessWidget {
  const Taxi(this.n, this.id, {super.key});
  final Nucleo n;
  final String id;

  Future<void> _activar(BuildContext context, bool si) async {
    if (!si) {
      if (n.estado.turnoAbierto(vehiculo: id) != null) return avisar(context, 'Está en la calle. Liquide el turno primero.');
      final placa = n.estado.placa(id);
      if (!await _preguntar(context, '¿Desactivar el $placa?', 'Deja de salir en Hoy. Sus turnos y cuentas se conservan, y lo puede activar otra vez.', 'Desactivar')) return;
    }
    n.registrar([(tabla: 'vehiculos', operacion: 'update', id: id, datos: {'activo': si})]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: n,
        builder: (_, _) {
          final e = n.dentro ? n.estado : null, v = e?.fila('vehiculos', id);
          if (e == null || v == null) return const Scaffold();
          final hoy = fechaBogota(DateTime.now()), activo = v['activo'] != false;
          final vigente = e.tarifa(id, hoy), proximas = e.tarifasDesde(id, hoy);
          final domingo = e.tarifaVigente(id, hoy)?['cuota_domingo_cop'] as int?;
          final gente = [for (final u in e.conductores) if (u['rol'] != 'dueno' && (u['activo'] != false || e.puedeTomar(id, u['id']))) u];
          return Scaffold(
            appBar: AppBar(title: Text(e.placa(id))),
            body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              if (!activo) const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Este taxi está desactivado.')),
              ListTile(
                title: const Text('Datos'),
                subtitle: Text([v['marca'], v['linea'], v['anio'], if (v['numero_interno'] != null) 'móvil ${v['numero_interno']}'].nonNulls.join(' ').ifVacio('Sin marca ni modelo')),
                trailing: const Icon(Icons.edit),
                onTap: () => ir(context, DatosTaxi(n, id: id)),
              ),
              ListTile(
                title: Text(vigente == null ? 'Sin cuota' : 'Cuota ${pesos(vigente)}'),
                subtitle: Text([
                  if (domingo != null) 'Domingos ${pesos(domingo)}',
                  for (final t in proximas) 'Desde el ${diaCorto(t['desde'] as String)}: ${pesos(t['cuota_cop'] as int)}',
                  if (e.rol != 'dueno') 'La cuota la pone el dueño',
                ].join('\n').ifVacio('Igual todos los días')),
                trailing: e.rol == 'dueno' ? const Icon(Icons.edit) : null,
                onTap: e.rol == 'dueno' ? () => ir(context, CambiarCuota(n, id)) : null,
              ),
              const _Titulo('Quién lo puede tomar'),
              if (gente.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('Todavía no hay conductores. Agréguelos en Ajustes, Personas.')),
              for (final u in gente)
                SwitchListTile(
                  title: Text(u['nombre'] as String),
                  value: e.puedeTomar(id, u['id']),
                  onChanged: (si) => _habilitar(n, id, u['id'] as String, si),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                child: OutlinedButton(onPressed: () => _activar(context, !activo), child: Text(activo ? 'Desactivar taxi' : 'Activar taxi')),
              ),
            ]),
          );
        },
      );
}

extension on String {
  String ifVacio(String otro) => isEmpty ? otro : this;
}

/// Agrega un taxi, o corrige sus datos si llega [id]. La placa no cambia: identifica sus cuentas.
class DatosTaxi extends StatefulWidget {
  const DatosTaxi(this.n, {super.key, this.id});
  final Nucleo n;
  final String? id;
  @override
  State<DatosTaxi> createState() => _DatosTaxiState();
}

class _DatosTaxiState extends State<DatosTaxi> {
  late final Fila? _v = widget.n.estado.fila('vehiculos', widget.id);
  late final _placa = TextEditingController();
  late final _marca = TextEditingController(text: _v?['marca'] as String?);
  late final _linea = TextEditingController(text: _v?['linea'] as String?);
  late final _anio = TextEditingController(text: '${_v?['anio'] ?? ''}');
  late final _movil = TextEditingController(text: _v?['numero_interno'] as String?);
  final _km = TextEditingController(), _cuota = TextEditingController(), _domingo = TextEditingController();
  final _elegidos = <String>{};
  String? _error;
  Estado get e => widget.n.estado;
  bool get _nuevo => widget.id == null;
  bool get _dueno => e.rol == 'dueno';

  @override
  void dispose() {
    for (final c in [_placa, _marca, _linea, _anio, _movil, _km, _cuota, _domingo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _guardar() {
    final placa = _placa.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), ''), km = numero(_km.text), cuota = numero(_cuota.text);
    final anio = int.tryParse(_anio.text), igual = e.filas('vehiculos').where((v) => v['placa'] == placa).firstOrNull;
    final problema = switch (null) {
      _ when _nuevo && !RegExp(r'^[A-Z]{3}\d{3}$').hasMatch(placa) => 'La placa son tres letras y tres números.',
      _ when _nuevo && igual != null => igual['activo'] == false ? 'Ese taxi ya existe y está desactivado. Actívelo en la lista.' : 'Ya hay un taxi con esa placa.',
      _ when _anio.text.isNotEmpty && (anio == null || anio < 1980 || anio > DateTime.now().year + 1) => 'Revise el modelo: es un año de cuatro números.',
      _ when _nuevo && km == null => 'Escriba el kilometraje del tablero.',
      _ when _nuevo && _dueno && cuota == null => 'Escriba la cuota. Si no cobra cuota, ponga 0.',
      _ => null,
    };
    if (problema != null) return setState(() => _error = problema);
    String? texto(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final datos = <String, Object?>{'marca': texto(_marca), 'linea': texto(_linea), 'anio': anio, 'numero_interno': texto(_movil)};
    if (_nuevo) {
      final id = nuevoId(), hora = ahora();
      widget.n.registrar([
        (tabla: 'vehiculos', operacion: 'insert', id: id, datos: {'placa': placa, ...datos}),
        (tabla: 'lecturas_km', operacion: 'insert', id: null, datos: {'vehiculo_id': id, 'km': km, 'leido_en': hora}),
        if (_dueno)
          (tabla: 'tarifas', operacion: 'insert', id: null, datos: {
            'vehiculo_id': id, 'desde': fechaBogota(DateTime.now()), 'cuota_cop': cuota, 'cuota_domingo_cop': numero(_domingo.text),
          }),
        for (final u in _elegidos) (tabla: 'habilitaciones', operacion: 'insert', id: null, datos: {'vehiculo_id': id, 'conductor_id': u, 'desde': hora}),
      ]);
    } else {
      // Solo lo que cambió, para no pisar lo que otro corrigió en su celular.
      datos.removeWhere((k, v) => v == _v?[k]);
      if (datos.isNotEmpty) widget.n.registrar([(tabla: 'vehiculos', operacion: 'update', id: widget.id, datos: datos)]);
    }
    avisar(context, _nuevo ? 'Taxi agregado' : 'Datos guardados');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    Widget campo(TextEditingController c, String etiqueta, {String? ayuda, bool foco = false, bool mayusculas = false, bool numeros = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextField(
            controller: c,
            autofocus: foco,
            maxLength: 40,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            keyboardType: numeros ? TextInputType.number : null,
            textCapitalization: mayusculas ? TextCapitalization.characters : TextCapitalization.words,
            decoration: InputDecoration(labelText: etiqueta, helperText: ayuda),
          ),
        );
    final gente = [for (final u in e.conductores) if (u['rol'] != 'dueno' && u['activo'] != false) u];
    return Scaffold(
      appBar: AppBar(title: Text(_nuevo ? 'Agregar taxi' : 'Datos del ${e.placa(widget.id)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_nuevo) ...[
          campo(_placa, 'Placa', foco: true, mayusculas: true),
          CampoNumero(_km, 'Kilometraje', ayuda: 'El que marca hoy el tablero'),
          const SizedBox(height: 16),
          if (_dueno) ...[
            CampoNumero(_cuota, 'Cuota por turno', dinero: true),
            const SizedBox(height: 16),
            CampoNumero(_domingo, 'Cuota del domingo (opcional)', dinero: true, ayuda: 'Vacío: igual que los demás días'),
          ] else
            const Text('La cuota la pone el dueño. Mientras tanto, usted la escribe al entregar el taxi.'),
          if (gente.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Text('Quién lo puede tomar')),
          for (final u in gente)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(u['nombre'] as String),
              value: _elegidos.contains(u['id']),
              onChanged: (si) => setState(() => si! ? _elegidos.add(u['id'] as String) : _elegidos.remove(u['id'])),
            ),
          const Padding(padding: EdgeInsets.only(top: 24, bottom: 16), child: Text('Lo demás es opcional')),
        ],
        if (e.modelos.isNotEmpty) ...[
          OutlinedButton.icon(
            onPressed: () async {
              final m = await Navigator.of(context).push(MaterialPageRoute<Fila>(builder: (_) => ElegirModelo(e.modelos)));
              if (m == null || !mounted) return;
              _marca.text = m['marca'] as String;
              _linea.text = m['linea'] as String;
            },
            icon: const Icon(Icons.search),
            label: const Text('Buscar el carro en la lista'),
          ),
          const SizedBox(height: 16),
        ],
        campo(_marca, 'Marca'),
        campo(_linea, 'Línea', ayuda: 'Por ejemplo, Picanto'),
        campo(_anio, 'Modelo (año)', numeros: true),
        campo(_movil, 'Número de móvil'),
        _Error(_error),
        const SizedBox(height: 8),
        FilledButton(onPressed: _guardar, child: Text(_nuevo ? 'Agregar taxi' : 'Guardar')),
      ]),
    );
  }
}

/// Los modelos que se han vendido como taxi en Colombia. Devuelve el elegido.
class ElegirModelo extends StatefulWidget {
  const ElegirModelo(this.modelos, {super.key});
  final List<Fila> modelos;
  @override
  State<ElegirModelo> createState() => _ElegirModeloState();
}

class _ElegirModeloState extends State<ElegirModelo> {
  String _busca = '';

  static String _plano(String s) => s.toLowerCase().replaceAll('ú', 'u').replaceAll('ó', 'o').replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i');

  @override
  Widget build(BuildContext context) {
    final palabras = _plano(_busca).split(' ').where((p) => p.isNotEmpty);
    final lista = [for (final m in widget.modelos) if (palabras.every(_plano(Estado.nombreModelo(m)).contains)) m];
    return Scaffold(
      appBar: AppBar(title: const Text('Elegir el carro')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            autofocus: true,
            onChanged: (t) => setState(() => _busca = t),
            decoration: const InputDecoration(labelText: 'Marca, línea o nombre del taxi', prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: lista.isEmpty
              ? const Padding(padding: EdgeInsets.all(16), child: Text('No está en la lista. Vuelva y escriba la marca y la línea.'))
              : ListView(children: [
                  for (final m in lista)
                    ListTile(
                      title: Text('${m['marca']} ${m['linea']}'),
                      subtitle: switch ([
                        m['como_taxi'], m['motor'], if (m['energia'] == 'electrico') 'eléctrico', if (m['energia'] == 'diesel') 'diésel',
                        switch ((m['desde'], m['hasta'])) { (null, null) => null, (final d, null) => 'desde $d', (null, final h) => 'hasta $h', (final d, final h) => '$d a $h' },
                      ].nonNulls.join(' · ')) { '' => null, final s => Text(s) },
                      onTap: () => Navigator.of(context).pop(m),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class CambiarCuota extends StatefulWidget {
  const CambiarCuota(this.n, this.vehiculo, {super.key});
  final Nucleo n;
  final String vehiculo;
  @override
  State<CambiarCuota> createState() => _CambiarCuotaState();
}

class _CambiarCuotaState extends State<CambiarCuota> {
  late final Fila? _actual = widget.n.estado.tarifaVigente(widget.vehiculo, fechaBogota(DateTime.now()));
  String _texto(String campo) => _actual?[campo] == null ? '' : miles(_actual![campo] as int);
  late final _cuota = TextEditingController(text: _texto('cuota_cop')), _domingo = TextEditingController(text: _texto('cuota_domingo_cop'));
  String _desde = fechaBogota(DateTime.now());
  String? _error;

  @override
  void dispose() {
    _cuota.dispose();
    _domingo.dispose();
    super.dispose();
  }

  Future<void> _elegirDia() async {
    final hoy = DateTime.parse(fechaBogota(DateTime.now()));
    final d = await showDatePicker(context: context, initialDate: DateTime.parse(_desde), firstDate: hoy, lastDate: hoy.add(const Duration(days: 365)));
    if (d != null) setState(() => _desde = d.toIso8601String().substring(0, 10));
  }

  void _guardar() {
    final cuota = numero(_cuota.text);
    if (cuota == null) return setState(() => _error = 'Escriba la cuota. Si no cobra cuota, ponga 0.');
    widget.n.registrar([
      (tabla: 'tarifas', operacion: 'insert', id: null, datos: {
        'vehiculo_id': widget.vehiculo, 'desde': _desde, 'cuota_cop': cuota, 'cuota_domingo_cop': numero(_domingo.text),
      }),
    ]);
    avisar(context, 'Cuota guardada');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Cuota del ${widget.n.estado.placa(widget.vehiculo)}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          CampoNumero(_cuota, 'Cuota por turno', dinero: true, foco: true),
          const SizedBox(height: 16),
          CampoNumero(_domingo, 'Cuota del domingo (opcional)', dinero: true, ayuda: 'Vacío: igual que los demás días'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _elegirDia,
            icon: const Icon(Icons.calendar_today),
            label: Text(_desde == fechaBogota(DateTime.now()) ? 'Desde hoy' : 'Desde el ${diaCorto(_desde)}'),
          ),
          const SizedBox(height: 8),
          const Text('Vale para los turnos que se abran desde ese día. Los que ya están abiertos no cambian.'),
          _Error(_error),
          const SizedBox(height: 24),
          FilledButton(onPressed: _guardar, child: const Text('Guardar')),
        ]),
      );
}

// ---------------------------------------------------------------- Personas

class Personas extends StatelessWidget {
  const Personas(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) => _Lista(
        n: n,
        titulo: 'Personas',
        agregar: 'Agregar persona',
        alAgregar: () => ir(context, NuevaPersona(n)),
        vacio: 'Todavía no hay personas.',
        filas: (e) => e.filas('usuarios').toList()..sort((a, b) => (a['nombre'] as String).toLowerCase().compareTo((b['nombre'] as String).toLowerCase())),
        fila: (u) => ListTile(
          leading: const Icon(Icons.person),
          title: Text(u['nombre'] as String),
          subtitle: Text('${_roles[u['rol']]}${u['pendiente'] == true ? ' · aún no ha entrado' : ''}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => ir(context, Persona(n, u['id'] as String)),
        ),
      );
}

/// Lo que hay que decirle a la persona para que entre. El código no se vuelve a ver.
Future<void> _mostrarCodigo(BuildContext context, String nombre, Map<String, Object?> r) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: Text('Código para $nombre'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
            FittedBox(child: SelectableText('${r['codigo']}', style: Theme.of(d).textTheme.headlineMedium)),
            Text('En Taxitag toca «Tengo un código» y escribe ${r['usuario']}, este código y la clave que quiera usar.'),
            const Text('Sirve una vez y vence en 7 días. Déselo solo a esa persona: con él se entra a su cuenta.'),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: 'Taxitag: toque «Tengo un código» y entre con ${r['usuario']}. Su código es ${r['codigo']} y vence en 7 días.'));
              if (d.mounted) avisar(d, 'Copiado');
            },
            child: const Text('Copiar mensaje'),
          ),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Listo')),
        ],
      ),
    );

String _falla(Object e) => e is ErrorApi
    ? (e.estado >= 500 ? 'El servidor falló. Intente otra vez.' : e.mensaje)
    : 'No hay señal. El código lo da el servidor, así que para esto se necesita.';

class NuevaPersona extends StatefulWidget {
  const NuevaPersona(this.n, {super.key});
  final Nucleo n;
  @override
  State<NuevaPersona> createState() => _NuevaPersonaState();
}

class _NuevaPersonaState extends State<NuevaPersona> {
  // Fijo mientras la pantalla esté abierta: si se pierde la respuesta, repetir no crea otra persona.
  final _id = nuevoId();
  final _nombre = TextEditingController(), _usuario = TextEditingController();
  String _rol = 'conductor';
  bool _ocupado = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _usuario.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) return setState(() => _error = 'Escriba el nombre.');
    if (_usuario.text.trim().isEmpty) return setState(() => _error = 'Escriba el celular o el correo.');
    // Con esto entra la persona: si está mal escrito, el código no le sirve.
    if (!usuarioValido(_usuario.text)) return setState(() => _error = 'Revise el celular (10 números, empieza por 3) o el correo.');
    setState(() { _ocupado = true; _error = null; });
    try {
      final r = await widget.n.invitar(_id, nombre, _usuario.text.trim(), _rol);
      if (!mounted) return;
      await _mostrarCodigo(context, nombre, r);
      if (!mounted) return;
      final nav = Navigator.of(context);
      // Sigue en su ficha, para decir qué taxis puede tomar.
      widget.n.estado.fila('usuarios', _id) == null ? nav.pop() : await nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => Persona(widget.n, _id)));
    } catch (e) {
      if (mounted) setState(() => _error = _falla(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Agregar persona')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _nombre, autofocus: true, maxLength: 80, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Nombre')),
          const SizedBox(height: 8),
          TextField(
            controller: _usuario,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Celular o correo', helperText: 'Con esto entra a la app. Revíselo bien.'),
          ),
          if (widget.n.estado.rol == 'dueno') ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _rol,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Qué hace', helperText: 'El administrador entrega y liquida taxis, recibe el dinero y agrega conductores.', helperMaxLines: 3),
              items: [for (final r in ['conductor', 'administrador']) DropdownMenuItem(value: r, child: Text(_roles[r]!))],
              onChanged: (v) => _rol = v!,
            ),
          ],
          _Error(_error),
          const SizedBox(height: 24),
          FilledButton(onPressed: _ocupado ? null : _guardar, child: Text(_ocupado ? 'Agregando…' : 'Agregar y dar código')),
        ]),
      );
}

class Persona extends StatefulWidget {
  const Persona(this.n, this.id, {super.key});
  final Nucleo n;
  final String id;
  @override
  State<Persona> createState() => _PersonaState();
}

class _PersonaState extends State<Persona> {
  bool _ocupado = false;
  Nucleo get n => widget.n;
  void _cambiar(Fila datos) => n.registrar([(tabla: 'usuarios', operacion: 'update', id: widget.id, datos: datos)]);

  Future<void> _nombre(String actual) async {
    final c = TextEditingController(text: actual);
    final nuevo = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nombre'),
        content: TextField(controller: c, autofocus: true, maxLength: 80, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          ListenableBuilder(
            listenable: c,
            builder: (_, _) => TextButton(onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(d, c.text.trim()), child: const Text('Guardar')),
          ),
        ],
      ),
    );
    if (nuevo != null && nuevo != actual) _cambiar({'nombre': nuevo});
  }

  Future<void> _codigo(Fila u) async {
    final nombre = u['nombre'] as String;
    if (u['pendiente'] != true &&
        !await _preguntar(context, '¿Dar un código nuevo?', 'Sirve si $nombre olvidó su clave. Al usarlo pone una nueva y se cierran sus sesiones.', 'Dar código')) {
      return;
    }
    setState(() => _ocupado = true);
    try {
      final r = await n.nuevoCodigo(widget.id);
      if (mounted) await _mostrarCodigo(context, nombre, r);
    } catch (e) {
      if (mounted) avisar(context, _falla(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _activar(Fila u, bool si) async {
    if (!si) {
      final t = n.estado.turnoAbierto(conductor: widget.id);
      if (t != null) return avisar(context, 'Tiene el ${n.estado.placa(t['vehiculo_id'])}. Liquide el turno primero.');
      if (!await _preguntar(context, '¿Desactivar a ${u['nombre']}?', 'No podrá entrar ni recibir taxis. Su cuenta y lo que deba se conservan.', 'Desactivar')) return;
    }
    _cambiar({'activo': si});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: n,
        builder: (_, _) {
          final e = n.dentro ? n.estado : null, u = e?.fila('usuarios', widget.id);
          if (e == null || u == null) return const Scaffold();
          final rol = u['rol'], activo = u['activo'] != false, yo = widget.id == n.yo;
          final manda = rol == 'conductor' || rol == 'administrador' && e.rol == 'dueno';
          final conduce = rol == 'conductor' || u['conduce'] == true;
          return Scaffold(
            appBar: AppBar(title: Text(u['nombre'] as String)),
            body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              ListTile(
                title: Text(u['nombre'] as String),
                subtitle: Text('${_roles[rol]}${activo ? '' : ' · desactivado'}'),
                trailing: manda || yo && rol == 'dueno' ? const Icon(Icons.edit) : null,
                onTap: manda || yo && rol == 'dueno' ? () => _nombre(u['nombre'] as String) : null,
              ),
              if (rol != 'conductor' && (manda || yo && rol == 'dueno'))
                SwitchListTile(title: const Text('También conduce'), value: conduce, onChanged: (si) => _cambiar({'conduce': si})),
              if (conduce && activo && rol != 'dueno') ...[
                const _Titulo('Qué taxis puede tomar'),
                if (e.taxis.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('Todavía no hay taxis. Agréguelos en Ajustes, Taxis.')),
                for (final v in e.taxis)
                  SwitchListTile(
                    title: Text(placaBonita(v['placa'] as String)),
                    value: e.puedeTomar(v['id'], widget.id),
                    onChanged: (si) => _habilitar(n, v['id'] as String, widget.id, si),
                  ),
              ],
              if (manda) ...[
                const _Titulo('Ingreso a la app'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Text(u['pendiente'] == true ? 'Aún no ha entrado. Igual ya se le puede entregar un taxi.' : 'Ya entra con su propia clave.'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                    if (activo) OutlinedButton(onPressed: _ocupado ? null : () => _codigo(u), child: const Text('Dar código nuevo')),
                    OutlinedButton(onPressed: () => _activar(u, !activo), child: Text(activo ? 'Desactivar persona' : 'Activar persona')),
                  ]),
                ),
              ],
            ]),
          );
        },
      );
}
