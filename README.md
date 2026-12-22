# FaroFur

FaroFur es una app nativa de la barra de menús de macOS. Evita el **reposo por inactividad de la Mac**, sin impedir el protector de pantalla, el apagado del monitor ni el bloqueo. No mueve el puntero, no desbloquea la sesión y no configura ni comprueba SSH, Tailscale o ChatGPT. El faro verde informa sobre energía, no sobre conectividad.

## Requisitos y compilación

- **Aplicación:** macOS 13.0 o posterior como objetivo provisional; binario Release universal (`arm64` y `x86_64`). Compilar para una arquitectura no equivale a haberla probado en ese equipo.
- **Construcción de referencia:** Xcode 26.1. El proyecto y esquema compartido están incluidos; no hay gestores de paquetes ni dependencias que instalar.
- **Pruebas automatizadas:** macOS 14 o posterior para el binario XCTest con este SDK, y un equipo compatible con el Xcode usado para construir. El destino de la app sigue en 13.0.

```sh
bash scripts/ci.sh
```

El comando compila Debug y Release, corre XCTest sin hospedar las pruebas en la app, y comprueba que Release es universal y tiene `LSUIElement` y el mínimo esperado. Guarda logs y un `.xcresult` en `.build/`; no registra el programa en Ítems de inicio ni lo ejecuta. También se puede abrir `FaroFur.xcodeproj` y elegir el esquema `FaroFur`. Si se cambia la estructura del proyecto, `xcodegen generate` regenera el `.xcodeproj` desde `project.yml` (herramienta opcional de edición; no es necesaria para compilar).

Para **instalación interna deliberada**, construye en Xcode con firma local («Sign to Run Locally»), cierra cualquier copia que esté en ejecución, copia `FaroFur.app` a Aplicaciones y ábrela desde ahí. El artefacto de CI no es un instalador firmado para distribución. Si macOS no permite abrir la app, no cambies Gatekeeper ni retires la cuarentena; utiliza una compilación interna autorizada o espera un paquete firmado y notarizado.

## Uso

Pulsa el faro en la barra de menús para abrir el panel. **Mantener activa la Mac** es tu solicitud; puede estar encendida aunque macOS no tenga una aserción activa de FaroFur.

| Indicador | Significado |
| --- | --- |
| Verde ✓ | FaroFur tiene una aserción propia confirmada. El panel muestra desde cuándo o hasta cuándo. |
| Amarillo ! | La solicitud está en pausa o hubo un error de energía. El panel indica el motivo y ofrece **Reintentar** cuando procede. Si macOS no confirma la liberación, se mantiene el amarillo aunque el interruptor ya esté apagado. |
| Gris − | Sin solicitud ni aserción propia: **Desactivada** o **Tiempo cumplido**. |

- **Indefinida** conserva la solicitud hasta apagarla o salir. **1 hora** cuenta 3.600 segundos continuos, incluidas pausas y reposo. Si cambias a esa duración mientras hay una solicitud, la hora empieza en ese momento.
- **Hasta…** propone hoy o mañana y muestra fecha, hora y desfase UTC antes de confirmar. Una hora inexistente debe sustituirse; si hay dos ocurrencias futuras, se puede elegir la primera o la segunda. Viajar no cambia el instante confirmado. Se recuerda la hora preferida, no una solicitud pendiente al relanzar.
- **Solo con corriente** está activado de inicio. Desconectar la corriente pausa la aserción sin parar el plazo.
- **Permitir reposo con batería baja** está activado de inicio. Con batería interna, pausa al 20 % o menos y reanuda al 25 % o al volver la corriente, si no queda otra restricción. No ordena el reposo. Una lectura desconocida solo detiene la aserción si se necesita para aplicar una regla. UPS se trata como fuente desconocida hasta validación.
- **Iniciar al abrir sesión** solicita a macOS abrir FaroFur en segundo plano al iniciar sesión, **sin desplegar el panel ni volver a mantener activa la Mac**. Si pide aprobación, se gestiona en Ajustes del Sistema → General → Ítems de inicio. FaroFur no solicita el registro hasta que pulses ese control.
- **Acerca de FaroFur ↗** abre el repositorio público en el navegador. **Buscar actualizaciones** consulta la última release en GitHub solo al pulsarlo (sin sondeo en segundo plano) y avisa si hay una versión nueva, con un enlace para abrir la release; no descarga ni instala nada automáticamente. **Cerrar FaroFur** termina la app y libera la aserción; cerrar el panel solamente no la libera.

## Consumo, diagnóstico y retirada

Mantener despierta la Mac aumenta el consumo, aunque FaroFur no sondea la energía periódicamente. No garantiza vigilia con tapa cerrada, reposo explícito, batería crítica, cierre de sesión, reinicio o apagado. Tampoco funciona antes de iniciar sesión.

Para diagnosticar una incidencia, revisa primero el estado del panel. `pmset -g assertions` permite comprobar localmente si aparece `FaroFur mantiene la Mac activa` como `PreventUserIdleSystemSleep` y distinguirla de aserciones de otros procesos. No compartas registros brutos que identifiquen equipos o procesos. La prueba opcional `bash scripts/check-native-assertion.sh --run` crea aserciones transitorias en un proceso de prueba aislado; no es necesaria para CI. Consulta el [protocolo de Mac real](docs/validacion.md) antes de comprobar reposo o acceso remoto.

Para desinstalar: desactiva **Iniciar al abrir sesión** si estaba activado, cierra FaroFur y retira la app de Aplicaciones. Si macOS bloquea la retirada del ítem, utiliza el panel de Ítems de inicio. No hay componentes adicionales que desinstalar.

## Documentación del proyecto

Este es el prototipo `0.1.0`, publicado en GitHub como primera release. Aún no hay una licencia decidida; sin `LICENSE` en el repositorio, todos los derechos quedan reservados por defecto.

- [Índice de documentación](docs/README.md): decisiones técnicas, validación y distribución.
- [Arquitectura](.architecture/README.md): componentes, ciclo de vida de una sesión y persistencia.
- [Navegación del código](.navigator/ai-context.md): punto de entrada, módulos y pruebas.
- [Historial de cambios](CHANGELOG.md).
