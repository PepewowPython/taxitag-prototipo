import 'package:material_ui/material_ui.dart';

import '../datos/nucleo.dart';
import '../dominio/estado.dart';
import '../dominio/formato.dart';
import 'ajustes.dart';
import 'cuentas.dart';
import 'ingreso.dart';
import 'perfil.dart';
import 'taxis.dart';
import 'turnos.dart';

void ir(BuildContext context, Widget pantalla) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => pantalla));

/// Confirma lo que ya quedó guardado en el celular.
void avisar(BuildContext context, String texto) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(texto), duration: const Duration(seconds: 2)));

class Inicio extends StatefulWidget {
  const Inicio(this.n, {super.key, this.franjaDemo});
  final Nucleo n;

  /// Solo en la demostración: cambiar de persona y simular la señal.
  final Widget? franjaDemo;
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  int _i = 0;

  Future<void> _salir() async {
    final p = widget.n.pendientes;
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: Text(p == 0
            ? 'Para volver a entrar necesita señal.'
            : 'Hay $p por enviar. Quedan guardados en este celular y salen cuando usted vuelva a entrar aquí.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (si == true) await widget.n.salir();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final secciones = [
      if (!n.estado.esConductor) (icono: Icons.local_taxi, nombre: 'Hoy', cuerpo: Hoy(n) as Widget),
      if (n.conduce || n.estado.esConductor) (icono: Icons.schedule, nombre: 'Mi turno', cuerpo: MiTurno(n)),
      if (n.estado.esConductor)
        (icono: Icons.receipt_long, nombre: 'Mi cuenta', cuerpo: Extracto(n, n.yo))
      else ...[
        (icono: Icons.payments, nombre: 'Quién debe', cuerpo: QuienDebe(n)),
        (icono: Icons.garage, nombre: 'Mis taxis', cuerpo: MisTaxis(n)),
      ],
      if (n.estado.esConductor) (icono: Icons.person, nombre: 'Perfil', cuerpo: Perfil(n)),
    ];
    final i = _i.clamp(0, secciones.length - 1);
    return Scaffold(
      appBar: AppBar(
        title: Text(n.empresa),
        actions: [
          if (!n.estado.esConductor) IconButton(onPressed: () => ir(context, Ajustes(n)), tooltip: 'Ajustes', icon: const Icon(Icons.settings)),
          if (widget.franjaDemo == null) IconButton(onPressed: _salir, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout)),
        ],
      ),
      body: Column(children: [
        ?widget.franjaDemo,
        FranjaSync(n),
        Expanded(child: RefreshIndicator(onRefresh: n.sincronizar, child: secciones[i].cuerpo)),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: [for (final s in secciones) NavigationDestination(icon: Icon(s.icono), label: s.nombre)],
      ),
    );
  }
}

/// Solo aparece cuando hay algo que saber: sin señal, por enviar, sesión vencida o cambios que no entraron.
class FranjaSync extends StatelessWidget {
  const FranjaSync(this.n, {super.key});
  final Nucleo n;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme, r = n.rechazados.length, p = n.pendientes;
    Widget franja(IconData icono, String texto, {bool mal = false, VoidCallback? alTocar}) => Material(
          color: mal ? c.errorContainer : c.tertiaryContainer,
          child: ListTile(dense: true, iconColor: mal ? c.onErrorContainer : c.onTertiaryContainer, textColor: mal ? c.onErrorContainer : c.onTertiaryContainer, leading: Icon(icono), title: Text(texto), trailing: alTocar == null ? null : const Icon(Icons.chevron_right), onTap: alTocar),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (n.sesionVencida)
        franja(Icons.lock, 'Su sesión venció. Entre otra vez para enviar lo pendiente.', mal: true,
            alTocar: () => ir(context, Ingreso(n, alEntrar: () => Navigator.of(context).popUntil((x) => x.isFirst))))
      else if (n.error != null)
        franja(Icons.error_outline, n.error!, mal: true)
      else if (n.sinSenal || p > 0 && !n.sincronizando)
        franja(Icons.cloud_off, p == 0 ? 'Sin señal' : 'Sin señal · $p por enviar. Está guardado en este celular.'),
      if (r > 0) franja(Icons.report, r == 1 ? '1 registro no entró' : '$r registros no entraron', mal: true, alTocar: () => ir(context, Rechazados(n))),
    ]);
  }
}

class Rechazados extends StatelessWidget {
  const Rechazados(this.n, {super.key});
  final Nucleo n;

  static String describir(Cambio c) => switch ((c.tabla, c.operacion)) {
        ('turnos', 'insert') => 'Entrega del taxi',
        ('turnos', _) => 'Anulación de un turno',
        ('cierres', 'insert') => 'Cierre del turno',
        ('cierres', _) => 'Corrección de un cierre',
        ('movimientos', 'insert') => 'Dinero por ${pesos(c.datos['valor_cop'] as int)}',
        ('movimientos', 'decidir') => 'Confirmación de dinero',
        ('movimientos', _) => 'Anulación de dinero',
        ('vehiculos', 'insert') => 'Taxi nuevo ${placaBonita(c.datos['placa'] as String)}',
        ('vehiculos', _) => 'Cambio en un taxi',
        ('lecturas_km', _) => 'Kilometraje del taxi',
        ('tarifas', _) => 'Cuota de ${pesos(c.datos['cuota_cop'] as int? ?? 0)}',
        ('habilitaciones', _) => 'Quién puede tomar un taxi',
        ('usuarios', _) => 'Cambio en una persona',
        ('gastos', 'insert') => 'Gasto por ${pesos(c.datos['valor_cop'] as int)}',
        ('gastos', 'decidir') => 'Aprobación de un gasto',
        ('gastos', _) => 'Anulación de un gasto',
        ('metas', _) => 'Meta de ${pesos(c.datos['meta_cop'] as int)}',
        ('cuaderno', 'insert') => 'Cuaderno: ${pesos(c.datos['valor_cop'] as int)}',
        ('cuaderno', _) => 'Borrado en el cuaderno',
        ('mantenimientos', _) => c.datos['nombre'] == null ? 'Cambio en un mantenimiento' : 'Mantenimiento ${c.datos['nombre']}',
        ('dias_especiales', _) => 'Día especial',
        ('papeles', _) => 'Papel de un taxi',
        ('novedades', 'insert') => 'Falla: ${c.datos['descripcion']}',
        ('novedades', _) => 'Falla arreglada',
        // Nunca el nombre de la tabla: no le dice nada a quien lo lee.
        _ => 'Otro cambio',
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('No entraron')),
        body: ListenableBuilder(
          listenable: n,
          builder: (_, _) => ListView(children: [
            const Padding(padding: EdgeInsets.all(16), child: Text('El servidor no aceptó estos registros y no cuentan en los saldos. Anote lo que haga falta y descártelos.')),
            for (final c in n.rechazados)
              ListTile(
                title: Text(describir(c)),
                subtitle: Text('${horaCorta(DateTime.parse(c.hechoEn))}\n${c.motivo}'),
                isThreeLine: true,
                trailing: TextButton(onPressed: () => n.descartar(c), child: const Text('Descartar')),
              ),
          ]),
        ),
      );
}
