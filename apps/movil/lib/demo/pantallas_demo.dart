import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../tema.dart';
import 'api_demo.dart';
import 'datos_demo.dart';

/// Reemplaza el ingreso: en la demostración se elige con quién entrar.
class ElegirPersona extends StatelessWidget {
  const ElegirPersona(this.n, this.demo, {super.key});
  final Nucleo n;
  final ApiDemo demo;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  const Center(child: Logo()),
                  Text('¿Con quién quiere entrar?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                  for (final p in personasDemo)
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(title: Text(p.papel), subtitle: Text('${p.nombre}. ${p.ve}'), trailing: const Icon(Icons.chevron_right), onTap: () => n.entrar(p.id, 'demo')),
                    ),
                  const Text('Es una demostración con datos inventados. Todo queda en este celular y nada se envía. No escriba datos reales.', textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Siempre a la vista: dice que es una demostración y deja cambiar de persona, cortar la señal y volver a empezar.
class FranjaDemo extends StatefulWidget {
  const FranjaDemo(this.n, this.demo, {super.key});
  final Nucleo n;
  final ApiDemo demo;
  @override
  State<FranjaDemo> createState() => _FranjaDemoState();
}

class _FranjaDemoState extends State<FranjaDemo> {
  Future<void> _reiniciar() async {
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Volver a empezar?'),
        content: const Text('Se borra lo que hizo en la demostración y vuelven los datos del principio.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Volver a empezar')),
        ],
      ),
    );
    if (si != true) return;
    await widget.n.salir();
    await widget.demo.reiniciar();
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colores.noche,
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Row(children: [
            const Expanded(child: Text('Demostración, datos inventados', style: TextStyle(color: Colors.white))),
            PopupMenuButton<VoidCallback>(
              tooltip: 'Opciones de la demostración',
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => widget.n.salir(), child: const Text('Cambiar de persona')),
                PopupMenuItem(
                  value: () {
                    setState(() => widget.demo.senal = !widget.demo.senal);
                    widget.n.sincronizar();
                  },
                  child: Text(widget.demo.senal ? 'Simular que no hay señal' : 'Volver a tener señal'),
                ),
                PopupMenuItem(value: _reiniciar, child: const Text('Volver a empezar')),
              ],
            ),
          ]),
        ),
      );
}
