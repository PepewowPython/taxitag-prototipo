import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'datos/api.dart';
import 'datos/base.dart';
import 'datos/boveda.dart';
import 'datos/nucleo.dart';
import 'demo/api_demo.dart';
import 'demo/pantallas_demo.dart';
import 'pantallas/ingreso.dart';
import 'pantallas/inicio.dart';
import 'tema.dart';

// En el emulador, 10.0.2.2 es este computador. Con un celular: --dart-define=API_URL=http://IP:3010
const _url = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:3010');

/// La demostración (CAM-10): el servidor se simula dentro del celular. Se arma con --dart-define=DEMO=true.
const _demo = bool.fromEnvironment('DEMO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final demo = _demo ? ApiDemo() : null;
  runApp(AppTaxitag(demo: demo, Nucleo(
    api: demo ?? Api(_url),
    boveda: BovedaSegura(),
    abrirBase: (usuario, llave) async => Base('${(await getApplicationSupportDirectory()).path}/taxitag_$usuario.db', llave),
  )));
}

class AppTaxitag extends StatefulWidget {
  const AppTaxitag(this.nucleo, {super.key, this.demo});
  final Nucleo nucleo;
  final ApiDemo? demo;
  @override
  State<AppTaxitag> createState() => _AppTaxitagState();
}

class _AppTaxitagState extends State<AppTaxitag> with WidgetsBindingObserver {
  late final Timer _reloj;
  Nucleo get n => widget.nucleo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    n.iniciar();
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => n.dentro ? n.sincronizar() : null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && n.dentro) n.sincronizar();
  }

  @override
  void dispose() {
    _reloj.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: widget.demo == null ? 'Taxitag' : 'Taxitag demo',
        debugShowCheckedModeBanner: false,
        theme: temaTaxitag(Brightness.light),
        darkTheme: temaTaxitag(Brightness.dark),
        locale: const Locale('es', 'CO'),
        supportedLocales: const [Locale('es', 'CO')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ListenableBuilder(
          listenable: n,
          builder: (_, _) => !n.listo
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : switch (widget.demo) {
                  null => n.dentro ? Inicio(n) : Ingreso(n),
                  // La llave: al cambiar de persona empieza en la primera pestaña.
                  final d => n.dentro ? Inicio(n, key: ValueKey(n.yo), franjaDemo: FranjaDemo(n, d)) : ElegirPersona(n, d),
                },
        ),
      );
}
