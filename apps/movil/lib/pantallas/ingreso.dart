import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../datos/nucleo.dart';
import '../dominio/formato.dart';
import '../tema.dart';

class Ingreso extends StatefulWidget {
  const Ingreso(this.n, {super.key, this.alEntrar});
  final Nucleo n;
  final VoidCallback? alEntrar;
  @override
  State<Ingreso> createState() => _IngresoState();
}

class _IngresoState extends State<Ingreso> {
  final _usuario = TextEditingController(), _clave = TextEditingController(), _codigo = TextEditingController();
  List<Map<String, Object?>>? _empresas;
  bool _ocupado = false, _ver = false, _conCodigo = false;
  String? _error;

  @override
  void dispose() {
    _usuario.dispose();
    _clave.dispose();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _entrar([String? empresa]) async {
    if (_usuario.text.trim().isEmpty || _clave.text.isEmpty) return setState(() => _error = 'Escriba su usuario y su clave.');
    if (_conCodigo && _codigo.text.trim().isEmpty) return setState(() => _error = 'Escriba el código que le dieron.');
    if (_conCodigo && _clave.text.length < 8) return setState(() => _error = 'La clave debe tener al menos 8 caracteres.');
    setState(() { _ocupado = true; _error = null; });
    try {
      if (_conCodigo) {
        await widget.n.usarCodigo(_usuario.text.trim(), _codigo.text.trim().toUpperCase(), _clave.text);
        return widget.alEntrar?.call();
      }
      final e = await widget.n.entrar(_usuario.text.trim(), _clave.text, empresa: empresa);
      if (e == null) return widget.alEntrar?.call();
      if (mounted) setState(() => _empresas = e);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.estado >= 500 ? 'El servidor falló. Intente otra vez.' : e.mensaje);
    } catch (_) {
      if (mounted) setState(() => _error = 'No hay conexión. Para entrar por primera vez necesita señal.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    const Center(child: Logo()),
                    if (_empresas != null) Text('¿A cuál empresa entra?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                    if (_empresas case final empresas?) ...[
                      for (final e in empresas)
                        FilledButton.tonal(onPressed: _ocupado ? null : () => _entrar(e['empresa_id'] as String), child: Text('${e['empresa']}')),
                      TextButton(onPressed: () => setState(() => _empresas = null), child: const Text('Volver')),
                    ] else ...[
                      TextField(controller: _usuario, keyboardType: TextInputType.emailAddress, autocorrect: false, autofillHints: const [AutofillHints.username], textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: 'Correo o teléfono')),
                      if (_conCodigo)
                        TextField(controller: _codigo, autocorrect: false, textCapitalization: TextCapitalization.characters, textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(labelText: 'Código')),
                      TextField(
                        controller: _clave,
                        obscureText: !_ver,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _entrar(),
                        decoration: InputDecoration(
                          labelText: _conCodigo ? 'Cree su clave' : 'Clave',
                          helperText: _conCodigo ? 'Mínimo 8 caracteres. Si ya usa Taxitag con otra empresa, escriba su misma clave.' : null,
                          helperMaxLines: 3,
                          suffixIcon: IconButton(
                            tooltip: _ver ? 'Ocultar la clave' : 'Ver la clave',
                            onPressed: () => setState(() => _ver = !_ver),
                            icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                          ),
                        ),
                      ),
                      FilledButton(onPressed: _ocupado ? null : _entrar, child: Text(_ocupado ? 'Entrando…' : 'Entrar')),
                      TextButton(
                        onPressed: _ocupado ? null : () => setState(() { _conCodigo = !_conCodigo; _error = null; _clave.clear(); }),
                        child: Text(_conCodigo ? 'Ya tengo clave' : 'Tengo un código'),
                      ),
                      if (!_conCodigo && widget.alEntrar == null)
                        TextButton(
                          onPressed: _ocupado ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CrearEmpresa(widget.n))),
                          child: const Text('Crear mi empresa'),
                        ),
                    ],
                    if (_error != null) Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class CrearEmpresa extends StatefulWidget {
  const CrearEmpresa(this.n, {super.key});
  final Nucleo n;
  @override
  State<CrearEmpresa> createState() => _CrearEmpresaState();
}

class _CrearEmpresaState extends State<CrearEmpresa> {
  final _id = nuevoId();
  final _empresa = TextEditingController(), _nombre = TextEditingController(), _usuario = TextEditingController(), _clave = TextEditingController();
  bool _conduce = false, _ocupado = false, _ver = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_empresa, _nombre, _usuario, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _crear() async {
    if ([_empresa, _nombre, _usuario].any((c) => c.text.trim().isEmpty)) return setState(() => _error = 'Llene todos los datos.');
    if (!usuarioValido(_usuario.text)) return setState(() => _error = 'Revise su celular (10 números, empieza por 3) o su correo.');
    if (_clave.text.length < 8) return setState(() => _error = 'La clave debe tener al menos 8 caracteres.');
    setState(() { _ocupado = true; _error = null; });
    final navegador = Navigator.of(context);
    try {
      await widget.n.crearEmpresa(_id, empresa: _empresa.text.trim(), nombre: _nombre.text.trim(), usuario: _usuario.text.trim(), clave: _clave.text, conduce: _conduce);
      navegador.popUntil((r) => r.isFirst);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.estado >= 500 ? 'El servidor falló. Intente otra vez.' : e.mensaje);
    } catch (_) {
      if (mounted) setState(() => _error = 'No hay conexión. Para crear la empresa necesita señal.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Crear mi empresa')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(controller: _empresa, maxLength: 80, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Nombre de la empresa', helperText: 'Si tiene un solo taxi, puede ser su nombre', counterText: '')),
            const SizedBox(height: 16),
            TextField(controller: _nombre, maxLength: 80, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(labelText: 'Su nombre', counterText: '')),
            const SizedBox(height: 16),
            TextField(controller: _usuario, keyboardType: TextInputType.emailAddress, autocorrect: false, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.newUsername],
                decoration: const InputDecoration(labelText: 'Su celular o correo', helperText: 'Con esto entra a la app')),
            const SizedBox(height: 16),
            TextField(
              controller: _clave,
              obscureText: !_ver,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Cree su clave',
                helperText: 'Mínimo 8 caracteres. Si ya usa Taxitag, escriba su misma clave.',
                helperMaxLines: 3,
                suffixIcon: IconButton(
                  tooltip: _ver ? 'Ocultar la clave' : 'Ver la clave',
                  onPressed: () => setState(() => _ver = !_ver),
                  icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('También manejo'), value: _conduce, onChanged: (v) => setState(() => _conduce = v)),
            const SizedBox(height: 8),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            FilledButton(onPressed: _ocupado ? null : _crear, child: Text(_ocupado ? 'Creando…' : 'Crear empresa')),
          ],
        ),
      );
}
