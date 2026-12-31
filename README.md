# Taxitag, demostración

App de Android para que dueños, administradores y conductores lleven las cuentas de sus taxis: quién tiene cada carro, cuánto debía entregar, cuánto entregó y cuánto debe. **No** sirve para pedir un taxi.

**Esto es una demostración, no el producto.** Funciona sin servidor y sin cuenta. La empresa, las personas, las placas y las cifras son inventadas. Todo queda en el celular y nada se envía. No escriba datos reales.

## Qué se puede probar

Al abrirla se elige con quién entrar:

| Persona | Qué ve |
| --- | --- |
| Dueña | Cuánto deja cada taxi, quién debe, papeles y mantenimientos por vencer |
| Administrador | Entregar un taxi, liquidar un turno y confirmar el dinero |
| Conductora | Su turno, su cuenta, su meta del día y su cuaderno, que nadie más ve |

Desde los tres puntos de arriba se cambia de persona, se simula que no hay señal y se vuelve a empezar.

## Armarla

Con Flutter 3.50.3:

```bash
cd apps/movil
flutter test test/demo_test.dart
TAXITAG_DEMO=1 flutter build apk --release --dart-define=DEMO=true
```

El flujo **Demostración**, en Actions, la arma, la prueba en Android 9 y 15 y la publica en Releases. Se lanza a mano.

## Qué hay aquí

Solo la app y lo necesario para armarla. El servidor, los documentos y los datos de la empresa no están en este repositorio.

Sin licencia: se puede ver, pero no copiar ni distribuir.
