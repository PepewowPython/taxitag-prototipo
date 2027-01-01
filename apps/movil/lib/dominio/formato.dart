/// Pesos: 20000 → $20.000
String pesos(num v) {
  final n = v.abs().round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
  return '${v < 0 ? '-' : ''}\$$n';
}

/// Solo los números de lo que se escribió: «80.000» → 80000. Los centavos se ignoran: «80.000,50» → 80000. Nulo si no hay o no cabe en la base.
int? numero(String s) {
  final n = int.tryParse(s.replaceFirst(RegExp(r',\d{1,2}\s*$'), '').replaceAll(RegExp(r'\D'), ''));
  return n == null || n > 2147483647 ? null : n;
}

/// Bogotá es UTC-5 todo el año. No se usa la zona del celular (RN-05).
DateTime enBogota(DateTime t) => t.toUtc().subtract(const Duration(hours: 5));

/// Lo que marca un reloj en Bogotá → el instante.
DateTime desdeBogota(int ano, int mes, int dia, int hora, int minuto) => DateTime.utc(ano, mes, dia, hora + 5, minuto);

String _dos(int n) => n.toString().padLeft(2, '0');
String fechaBogota(DateTime t) {
  final b = enBogota(t);
  return '${b.year}-${_dos(b.month)}-${_dos(b.day)}';
}

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// «2026-12-30» → 30 dic
String diaCorto(String fecha) {
  final p = fecha.split('-');
  return '${int.parse(p[2])} ${_meses[int.parse(p[1]) - 1]}';
}

/// Con el año solo si no es este: «3 mar 2027».
String fechaLarga(String fecha) => fecha.startsWith(fechaBogota(DateTime.now()).substring(0, 4)) ? diaCorto(fecha) : '${diaCorto(fecha)} ${fecha.substring(0, 4)}';

const _largos = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// «2026-12» → diciembre 2026
String mesLargo(String mes) => '${_largos[int.parse(mes.substring(5, 7)) - 1]} ${mes.substring(0, 4)}';

int diasHasta(String fecha) =>
    DateTime.parse('${fecha}T00:00:00Z').difference(DateTime.parse('${fechaBogota(DateTime.now())}T00:00:00Z')).inDays;

String textoVence(String fecha) => switch (diasHasta(fecha)) {
      < 0 => 'venció el ${fechaLarga(fecha)}',
      0 => 'vence hoy',
      1 => 'vence mañana',
      <= 30 && final d => 'vence en $d días',
      _ => 'vence el ${fechaLarga(fecha)}',
    };

String horaCorta(DateTime t) {
  final b = enBogota(t), h = b.hour % 12 == 0 ? 12 : b.hour % 12;
  final hora = '$h:${_dos(b.minute)} ${b.hour < 12 ? 'a. m.' : 'p. m.'}'.replaceAll(' ', '\u00A0'); // que no se parta entre renglones
  final hoy = DateTime.now(), dia = fechaBogota(t);
  if (dia == fechaBogota(hoy)) return hora;
  return '${dia == fechaBogota(hoy.subtract(const Duration(days: 1))) ? 'ayer' : diaCorto(dia)}, $hora';
}

/// Se guarda ZZA001 y se muestra ZZA 001.
String placaBonita(String p) => p.length == 6 && !p.contains(' ') ? '${p.substring(0, 3)} ${p.substring(3)}' : p;

/// Un celular de Colombia, con o sin +57 y espacios, o un correo.
bool usuarioValido(String u) {
  final t = u.trim(), d = t.replaceAll(RegExp(r'[\s\-()]'), '');
  if (t.contains('@')) return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
  return RegExp(r'^(\+?57)?3\d{9}$').hasMatch(d);
}
