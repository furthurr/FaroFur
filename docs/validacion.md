# Validación de FaroFur

## Repetición local

1. `bash scripts/ci.sh`: Debug, Release universal y XCTest sin abrir FaroFur. Los dobles cubren arranque en gris, cambios de energía, batería 20/25, datos ausentes y UPS, límites simultáneos, vencimiento en reposo, plazos reemplazados, horario de verano, errores de IOKit y el contrato de inicio de sesión.
2. `bash scripts/check-native-assertion.sh --run`: opcional y explícita. Un proceso de prueba de vida corta usa el adaptador real de producción. Cada ciclo comprueba línea base vacía, una única aserción de reposo del sistema (no de pantalla) y ausencia tras liberar. Usa limpieza de respaldo al fallar y no registra un ítem de inicio, no arranca la app y no ordena reposo. No equivale a la prueba de salida forzada de la app.
3. `bash scripts/test-package-macos.sh`: regresión del artefacto, separada de XCTest. Verifica por SHA-256 la fixture oficial de build 6 y comprueba el rechazo y el reempaquetado de una copia temporal.

### Evidencia de v0.4.0 (build 6)

- En un Air con macOS 26.3, `unzip` dejó 126 AppleDouble `._*` dentro de `FaroFur.app`; la verificación rechazó `Sparkle.framework` por contenidos no sellados. `ditto -x -k` sí extrajo una copia válida. SHA-256 del ZIP oficial: `434bdfc8cf2b46f652b53b3702c6bc9617ec2225d2e7c9bcffc4d50c33bc0a55`.
- En fase 1 (macOS 26.1), el script rechazó esa fixture con `unzip` por AppleDouble interno. El ZIP de prueba creado desde la extracción limpia de `ditto` pasó ambos extractores con symlinks intactos, cero `._*` internos y Developer ID, `codesign --verify --deep --strict`, Gatekeeper y ticket válidos. No se publicó ese ZIP de prueba.

### Actualización 0.4.1 (build 7)

En una MacBook Air con macOS 26.3, una copia aislada de la build 5 oficial ofreció 0.4.1 al pulsar **Buscar actualizaciones**. Tras aceptar la instalación, Sparkle relanzó la misma copia con versión 0.4.1 y compilación 7. La instalación original de Aplicaciones permaneció intacta.

- Sparkle rechazó la URL local `file://` con el código 2001. La prueba se completó con el mismo catálogo firmado servido en `http://127.0.0.1:18764/appcast.xml`. El registro confirmó la firma EdDSA del catálogo. El servidor se cerró y no quedó una URL de prueba persistente. La app relanzada usa el canal HTTPS oficial.
- La copia actualizada pasó `codesign --verify --deep --strict` y Gatekeeper la aceptó como Notarized Developer ID. No se encontraron archivos AppleDouble internos. El ZIP de 1 418 710 bytes pasó la validación independiente con `unzip` y `ditto`, incluidos enlaces de Sparkle y ticket.
- SHA-256 del ZIP de distribución — `e7f5889af283cfff212ca9c0aab05211c131b957163b86ea055a72008b384935`.
- SHA-256 del catálogo firmado probado — `8036a61d5fe76dbb1e6cd49bdef8f10615730b8f2b4d3442a642dd3bfbc9d7f4`.

Las preferencias iniciales estaban vacías. Queda por comprobar la conservación de preferencias no predeterminadas y del ítem de inicio de sesión en una prueba con esos valores configurados.

### Evidencia física inicial de la 0.4.0 experimental (build 5)

- Pedro confirmó en su Mac que, con el modo de tapa cerrada activado, cerrar la tapa mantuvo la Mac despierta; al reabrirla, el panel mostró estado verde y «Modo de tapa cerrada activo». No se registraron el modelo, la versión de macOS ni los controles de restauración, por lo que no valida otros equipos.
- Con la tapa abierta, la build 5 mostró «No se pudo activar el modo de tapa cerrada» aunque la protección por inactividad seguía activa. Ese falso error motivó distinguir solicitud, confirmación y posición de la tapa: abierta sin confirmar no es error; cerrada o desconocida sin confirmar, y la restauración fallida, sí se muestran.
- La corrección de ese comportamiento queda pendiente de prueba en una build posterior.

### Evidencia del prototipo 0.1.0

- macOS 26.1 (25B78), `arm64`, Xcode 26.1 (17B55): compilación Debug y Release, 27 pruebas sin fallos. Release contiene `arm64` y `x86_64`, ambos con mínimo 13.0.
- Sonda IOKit: 50 ciclos satisfactorios. Una sola `PreventUserIdleSystemSleep` del proceso de prueba, ninguna de pantalla y cero tras cada liberación.
- Evidencia generada bajo `.build/ci.*/` (logs y `.xcresult`) y `.build/native.*/result.log`. No se abrió la app, no se cambió la configuración del equipo y no se ejecutó el flujo de GitHub.

### Evidencia de v0.3.0 (compilación 4)

- `bash scripts/ci.sh`: 42 pruebas XCTest sin fallos; aplicación y framework Sparkle compilados para `arm64` y `x86_64`.
- Gatekeeper aceptó el `.app` exportado como **Notarized Developer ID**. Después de extraer el ZIP definitivo se verificaron de nuevo la firma y el ticket con `codesign` y `stapler`.
- En macOS 26.1, un controlador de prueba en una copia aislada con compilación 3 consultó un catálogo local firmado. Sparkle descargó el ZIP definitivo, instaló la compilación 4 y relanzó FaroFur. Al cambiar un byte del ZIP, Sparkle rechazó la descarga y dejó instalada la compilación 3.
- Esa prueba aislada verificó el motor de Sparkle, no la interacción con el panel en otra Mac, la URL pública del catálogo ni la conservación de preferencias e ítems de inicio tras una actualización real entre dos releases públicas. La instalación en Aplicaciones no se reemplazó durante esa prueba.
- En una prueba posterior, el usuario confirmó que el ZIP de distribución de v0.3.0 funcionó tras la instalación manual en una Mac Intel. No se registraron el modelo, la versión de macOS ni los controles probados; el resultado no valida Sparkle ni el protocolo de reposo en Intel.

## Matriz de compatibilidad

| Entorno | Evidencia requerida |
| --- | --- |
| Apple Silicon, macOS 26.1 | CI local y sonda IOKit; pendiente protocolo físico y de interfaz. |
| Intel, versión de macOS no registrada | Instalación manual y funcionamiento básico de v0.3.0 reportados por el usuario; pendiente validación detallada. |
| Intel, macOS 13.x | Binario `x86_64` compilado; pendiente ejecutar la app en esa combinación si se admite. |
| Apple Silicon, macOS 13.x | Mínimo de compilación declarado; pendiente ejecutar en versión mínima y revisar IOPS, UI y SMAppService. |
| Sistemas recientes e Intel admitidos | Antes de distribuir, probar la versión más reciente admitida para cada arquitectura que se anuncie. |
| Escritorio sin batería, portátil y UPS | Cubiertos escenarios simulados; validar lecturas y cambios reales. No interpretar UPS como corriente normal sin caracterizarla. |

## Protocolo físico — requiere revisión y una Mac de prueba autorizada

Anotar modelo, arquitectura, macOS, versión/commit de FaroFur, fuente, batería, tiempos ya configurados, servicios autorizados y resultado esperado/observado. No incluir nombre del equipo, cuentas, direcciones o registros privados. No cambiar ajustes de bloqueo, privacidad o red para obtener un resultado.

1. **Control:** con FaroFur cerrado y sin sesiones remotas activas, consultar `pmset -g assertions` y anotar interferencias. Esperar el intervalo habitual de reposo más cinco minutos. Contrastar con `pmset -g log`. Si el control no duerme por una causa ajena, la comparación no es concluyente.
2. **Verde:** repetir con FaroFur activo y tapa abierta. Verificar su única aserción `PreventUserIdleSystemSleep` y ninguna de pantalla. Observar cuándo actúan el protector, el bloqueo y el apagado del monitor según la configuración habitual.
3. **Acceso:** pasada la espera, abrir desde otro dispositivo una conexión inocua a SSH o Tailscale **previamente autorizados**, cerrarla y revisar si hubo un despertar por red o si la Mac ya estaba despierta. Verificar por separado ChatGPT si está disponible. Anotar si la pantalla se encendió o la sesión se desbloqueó. No instalar, configurar ni sondear servicios no disponibles.
4. **Liberación:** repetir al apagar el interruptor, al vencer el plazo, al cerrar FaroFur y al forzar su salida en la Mac de pruebas. Confirmar ausencia de su aserción y reposo posterior conforme al control. Repetir con bloqueo manual si es necesario para aislar el efecto de seguridad.
5. **Alimentación:** alternar corriente y batería, verificar pausas, reanudación y vencimiento; repetir 50 ciclos observando que nunca haya más de una aserción propia. No descargar deliberadamente a nivel crítico. Ensayar tapa/reinicio/reposo explícito por separado, solo con recuperación local y autorización. No esperar que la app mantenga vigilia en esas condiciones.
6. **Interfaz e inicio de sesión:** comprobar Tab, Espacio, Escape y retorno de foco desde el menú, acceso a la barra por teclado, VoiceOver, claro/oscuro, alto contraste, Retina y pantallas estrechas. En un entorno autorizado para modificar ítems, comprobar apertura manual, registro, aprobación, denegación, revocación y reinicio sin restauración de la solicitud.

### Presupuesto de recursos

Con la compilación Release sin depurador, esperar dos minutos y tomar tres muestras de diez minutos en gris, amarillo y verde, panel cerrado. Registrar CPU, memoria residente, energía y despertares en Monitor de Actividad e Instruments; repetir una muestra con panel abierto. Metas provisionales: CPU media inferior al 0,5 % de un núcleo, memoria residente inferior a 60 MiB y cero despertares periódicos por consultas propias con panel cerrado. Comparar memoria antes y después de 50 ciclos. Separar el coste de FaroFur del coste de mantener despierta toda la Mac. Estos objetivos todavía no son resultados medidos.
