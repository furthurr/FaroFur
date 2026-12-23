# FaroFur

FaroFur es una app nativa de la barra de menús de macOS. Evita el **reposo por inactividad de la Mac**, sin impedir el protector de pantalla, el apagado del monitor ni el bloqueo. No mueve el puntero, no desbloquea la sesión y no configura ni comprueba SSH, Tailscale o ChatGPT. El faro verde informa sobre energía, no sobre conectividad.

![Panel de FaroFur en la barra de menús de macOS, con el indicador verde y «Mantener activa la Mac» activado](./sample.avif)

## Instalación y actualización

1. Descarga el ZIP de macOS desde [GitHub Releases](https://github.com/furthurr/FaroFur/releases). El paquete de distribución de **v0.3.0** está firmado con Developer ID y notarizado por Apple; sirve para Apple Silicon e Intel.
2. Descomprime el ZIP. Si FaroFur está abierto, ciérralo desde el icono de la barra de menús. Copia `FaroFur.app` a **Aplicaciones** y ábrelo desde allí.
3. Si vienes de **v0.2.1 o anterior**, instala manualmente `v0.3.0` con este procedimiento una última vez. A partir de la versión con el canal firmado, pulsa el faro → **Buscar actualizaciones** y confirma la instalación cuando haya una versión nueva. FaroFur volverá a abrirse al terminar.

La versión y el número de compilación se muestran debajo del nombre de la app en el panel. Las compilaciones locales sin canal firmado solo ofrecen un enlace de descarga.

El ZIP de `v0.4.0` (build 6) podía dejar archivos AppleDouble en `Sparkle.framework` al extraer con `unzip`, lo que invalidaba la copia extraída. Para `v0.4.1` (build 7), el [flujo obligatorio de distribución](docs/distribucion.md#fase-1--planeación-y-reglas-preventivas-del-zip-macos) valida el mismo ZIP con `unzip` y `ditto` antes de calcular su SHA-256 y firmarlo para Sparkle. La [actualización de la build 5 a la 7](docs/validacion.md#actualización-041-build-7) se comprobó en una MacBook Air. Para instalar la versión desde FaroFur, pulsa **Buscar actualizaciones** y confirma la instalación.

## Requisitos y compilación

- **Aplicación:** macOS 13.0 o posterior como objetivo provisional; binario Release universal (`arm64` y `x86_64`). Se confirmó el funcionamiento básico de v0.3.0 tras instalarla manualmente en una Mac Intel; la versión de macOS no quedó registrada. Consulta la [matriz de compatibilidad](docs/validacion.md#matriz-de-compatibilidad) para ver qué sigue pendiente.
- **Construcción de referencia:** Xcode 26.1. El proyecto y esquema compartido están incluidos. Xcode descarga Sparkle 2.11.0 con Swift Package Manager la primera vez.
- **Pruebas automatizadas:** macOS 14 o posterior para el binario XCTest con este SDK, y un equipo compatible con el Xcode usado para construir. El destino de la app sigue en 13.0.

```sh
bash scripts/ci.sh
```

El comando compila Debug y Release, corre XCTest sin hospedar las pruebas en la app y comprueba que Release y Sparkle son universales, así como `LSUIElement` y el mínimo de macOS de FaroFur. Guarda logs y un `.xcresult` en `.build/`; no registra el programa en Ítems de inicio ni lo ejecuta. También se puede abrir `FaroFur.xcodeproj` y elegir el esquema `FaroFur`. Si se cambia la estructura del proyecto, `xcodegen generate` regenera el `.xcodeproj` desde `project.yml` (herramienta opcional de edición; no es necesaria para compilar).

Para **instalación interna deliberada**, construye en Xcode con una identidad Apple de desarrollo o distribución que permita cargar el framework de Sparkle con Hardened Runtime. Cierra cualquier copia que esté en ejecución, copia `FaroFur.app` a Aplicaciones y ábrela desde ahí. El artefacto de CI no es un instalador firmado para distribución. Si macOS no permite abrir la app, no cambies Gatekeeper ni retires la cuarentena; utiliza una compilación interna autorizada o espera un paquete firmado y notarizado.

## Uso

Pulsa el faro en la barra de menús para abrir el panel. **Mantener activa la Mac** es tu solicitud; puede estar encendida aunque macOS no tenga una aserción activa de FaroFur.

| Indicador | Significado |
| --- | --- |
| Verde ✓ | FaroFur tiene una aserción propia confirmada. El panel muestra desde cuándo o hasta cuándo. |
| Amarillo ! | La solicitud está en pausa o hubo un error de energía. El panel indica el motivo y ofrece **Reintentar** cuando procede. Si macOS no confirma la liberación, se mantiene el amarillo aunque el interruptor ya esté apagado. |
| Gris − | Sin solicitud ni aserción propia: **Desactivada** o **Tiempo cumplido**. |

- **Indefinida** conserva la solicitud hasta apagarla o salir. **1 hora** cuenta 3.600 segundos continuos, incluidas pausas y reposo. Si cambias a esa duración mientras hay una solicitud, la hora empieza en ese momento.
- **Hasta…** propone hoy o mañana y muestra fecha, hora y desfase UTC antes de confirmar. Una hora inexistente debe sustituirse; si hay dos ocurrencias futuras, se puede elegir la primera o la segunda. Viajar no cambia el instante confirmado. Se recuerda la hora preferida, no una solicitud pendiente al relanzar.
- El encabezado muestra un consejo general de ventilación y corriente. No cambia las reglas de energía: **Solo con corriente** está activado de inicio y, cuando está habilitado, desconectar la corriente pausa la aserción sin parar el plazo.
- **Mantener activa con la tapa cerrada** solo aparece en portátiles. Es experimental, se activa solo para la sesión y requiere corriente. Con la tapa abierta puede quedar preparado sin marcar error; FaroFur no afirma esa protección adicional hasta confirmarla. No bloquea la sesión ni cambia la configuración de macOS.
- **Permitir reposo con batería baja** está activado de inicio. Con batería interna, pausa al 20 % o menos y reanuda al 25 % o al volver la corriente, si no queda otra restricción. No ordena el reposo. Una lectura desconocida solo detiene la aserción si se necesita para aplicar una regla. UPS se trata como fuente desconocida hasta validación.
- **Iniciar al abrir sesión** solicita a macOS abrir FaroFur en segundo plano al iniciar sesión, **sin desplegar el panel ni volver a mantener activa la Mac**. Si pide aprobación, se gestiona en Ajustes del Sistema → General → Ítems de inicio. FaroFur no solicita el registro hasta que pulses ese control.
- Debajo de **FaroFur** aparece la **versión y el número de compilación instalados**. **Acerca de FaroFur ↗** abre el repositorio público en el navegador.
- **Buscar actualizaciones** solo consulta al pulsarlo. En una compilación con el [canal firmado habilitado](docs/distribucion.md#actualizaciones-desde-la-app), FaroFur puede descargar e instalar una versión nueva tras tu confirmación y volver a abrirse. Las compilaciones sin ese canal siguen ofreciendo el enlace a GitHub para actualizar manualmente.
- **Cerrar FaroFur** termina la app y libera la aserción; cerrar el panel solamente no la libera.

## Consumo, diagnóstico y retirada

Mantener despierta la Mac aumenta el consumo, aunque FaroFur no sondea la energía periódicamente. El modo experimental de tapa cerrada tampoco garantiza vigilia en todos los equipos, ni con reposo explícito, batería crítica, cierre de sesión, reinicio o apagado. Tampoco funciona antes de iniciar sesión.

Para diagnosticar una incidencia, revisa primero el estado del panel. `pmset -g assertions` permite comprobar localmente si aparece `FaroFur mantiene la Mac activa` como `PreventUserIdleSystemSleep` y distinguirla de aserciones de otros procesos. No compartas registros brutos que identifiquen equipos o procesos. La prueba opcional `bash scripts/check-native-assertion.sh --run` crea aserciones transitorias en un proceso de prueba aislado; no es necesaria para CI. Consulta el [protocolo de Mac real](docs/validacion.md) antes de comprobar reposo o acceso remoto.

Para desinstalar: desactiva **Iniciar al abrir sesión** si estaba activado, cierra FaroFur y retira la app de Aplicaciones. Si macOS bloquea la retirada del ítem, utiliza el panel de Ítems de inicio. No hay componentes adicionales que desinstalar.

## Documentación del proyecto

- [Índice de documentación](docs/README.md): decisiones técnicas, validación y distribución.
- [Arquitectura](.architecture/README.md): componentes, ciclo de vida de una sesión y persistencia.
- [Navegación del código](.navigator/ai-context.md): punto de entrada, módulos y pruebas.
- [Historial de cambios](CHANGELOG.md).

## Autor

[Pedro G. V. @furthurr](https://github.com/furthurr)

- **GitHub:** [https://github.com/furthurr](https://github.com/furthurr)
- **Email:** [pedrogvas@gmail.com](mailto:pedrogvas@gmail.com)

## Licencia

[MIT](LICENSE)
