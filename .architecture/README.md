# Arquitectura — FaroFur

## Estado de sincronización

- **Tecnología:** Swift 6, AppKit, SwiftUI, IOKit y ServiceManagement.
- **Modo:** ligero (`lite`), un producto y un proceso de aplicación.
- **Última actualización:** 2026-12-22, a partir del árbol local.
- **Baseline Git:** no verificable; el repositorio aún no tiene commits.

## Contexto para IA

FaroFur es una utilidad de la barra de menús que evita el reposo por inactividad del sistema sin controlar la pantalla, el bloqueo ni la red. `AppDelegate` compone la UI, los controladores y los adaptadores. `SessionController` distingue la solicitud del usuario de la aserción que macOS reconoce. La UI solo presenta el estado e invoca los controladores; las llamadas nativas de energía e inicio de sesión viven en `Platform/`. Las carpetas son límites lógicos, no frameworks independientes: el código de la aplicación vive en un único target Xcode.

## Contexto (C4 · nivel 1)

```mermaid
flowchart LR
    person(["Persona usuaria"]) -->|"Configura y consulta desde la barra de menús"| farofur["FaroFur — utilidad local"]
    farofur -->|"Solicita, inspecciona y libera una aserción de reposo por inactividad"| power["macOS · IOKit"]
    power -->|"Notifica cambios de alimentación y entrega lecturas"| farofur
    farofur -->|"Consulta y cambia el registro de inicio de sesión a petición"| login["macOS · ServiceManagement"]
    farofur -->|"Lee y escribe preferencias locales"| prefs["macOS · UserDefaults"]
```

La app no necesita backend, helper ni LaunchAgent, y no comprueba si otros servicios son accesibles. Su único uso de red es la comprobación manual de actualizaciones: al pulsar **Buscar actualizaciones** en el panel consulta la última release pública en GitHub (`FaroFur/Core/UpdateCheck.swift`), sin sondeo en segundo plano, telemetría ni instalación automática. `LSUIElement` declara el tipo de aplicación que corre sin icono en el Dock: [`Info.plist:25–26`](../FaroFur/Info.plist#L25-L26).

## Responsabilidades y dependencias

| Límite | Responsabilidad y fuentes |
| --- | --- |
| Composición | [`FaroFurApp.swift:3–40`](../FaroFur/FaroFurApp.swift#L3-L40) inicia `NSApplication`, inyecta reloj, preferencias y adaptadores; conecta cambios de alimentación, despertar y cambios de reloj o zona. |
| Presentación → Core | [`FaroStatusItem.swift:16–52`](../FaroFur/UI/FaroStatusItem.swift#L16-L52) monta el icono y observa la sesión. [`FaroStatusItem.swift:61–87`](../FaroFur/UI/FaroStatusItem.swift#L61-L87) crea y desmonta el panel SwiftUI. [`ControlPanel.swift:81–109`](../FaroFur/UI/ControlPanel.swift#L81-L109) envía acciones al controlador; [`StatusAppearance.swift:4–29`](../FaroFur/UI/StatusAppearance.swift#L4-L29) traduce el estado a color y símbolo. |
| Core | [`SessionController.swift:55–87`](../FaroFur/Core/SessionController.swift#L55-L87) concentra el estado en `MainActor`, con dependencias inyectadas. [`PowerPolicy.swift:36–73`](../FaroFur/Core/PowerPolicy.swift#L36-L73) calcula restricciones y define el contrato de aserción; [`Timing.swift:3–31`](../FaroFur/Core/Timing.swift#L3-L31) define el reloj y su implementación. |
| Platform → contratos de Core | [`NativePower.swift:6–44`](../FaroFur/Platform/NativePower.swift#L6-L44) adapta `IOPMAssertion`; [`NativePower.swift:105–138`](../FaroFur/Platform/NativePower.swift#L105-L138) observa energía en el *run loop* principal. [`SystemLoginService.swift:3–19`](../FaroFur/Platform/SystemLoginService.swift#L3-L19) adapta `SMAppService.mainApp`. |
| XCTest | [`project.yml:27–38`](../project.yml#L27-L38) compila las fuentes de Core y `NativePower.swift` junto con las pruebas. No carga la app ni verifica por sí solo el panel o el registro real de ítems de inicio. |

## Flujo de una sesión

1. **Arranque:** se cargan preferencias y se instala la observación de energía; no se reconstruye ninguna solicitud. La sesión parte de `.off`. Abrir el panel no crea una aserción. Fuentes: [`SessionController.swift:55–87`](../FaroFur/Core/SessionController.swift#L55-L87) y [`FaroFurApp.swift:26–40`](../FaroFur/FaroFurApp.swift#L26-L40).
2. **Activación:** el interruptor representa la *solicitud*. El controlador muestrea energía, programa el vencimiento si existe y reconcilia la aserción. Solo confirma `.active` si puede adquirirla o conservarla sin incertidumbre. Fuentes: [`SessionController.swift:91–114`](../FaroFur/Core/SessionController.swift#L91-L114), [`SessionController.swift:230–248`](../FaroFur/Core/SessionController.swift#L230-L248) y [`SessionController.swift:287–320`](../FaroFur/Core/SessionController.swift#L287-L320).
3. **Cambios de energía:** la política puede dejar la solicitud en pausa y liberar la aserción sin detener el plazo. Con protección de batería, entra en pausa al 20 % o menos y abandona ese límite al alcanzar el 25 % o volver a corriente; todavía pueden aplicar otros límites. UPS se clasifica como fuente desconocida, no como corriente confirmada. Fuentes: [`PowerPolicy.swift:36–61`](../FaroFur/Core/PowerPolicy.swift#L36-L61), [`NativePower.swift:54–101`](../FaroFur/Platform/NativePower.swift#L54-L101).
4. **Plazos y despertar:** «1 hora» se mide con `ContinuousClock` e incluye reposo y pausas. «Hasta…» valida la hora civil en el calendario local y conserva el `Date` confirmado; un cambio de reloj civil reevalúa el vencimiento, un cambio de zona no sustituye ese instante. La modalidad indefinida no agenda vencimiento. Despertar comprueba primero si la solicitud ya venció; un callback cancelado o anterior no puede vencer una solicitud reemplazada. Fuentes: [`Timing.swift:10–85`](../FaroFur/Core/Timing.swift#L10-L85), [`SessionController.swift:129–148`](../FaroFur/Core/SessionController.swift#L129-L148), [`SessionController.swift:179–196`](../FaroFur/Core/SessionController.swift#L179-L196) y [`SessionController.swift:250–285`](../FaroFur/Core/SessionController.swift#L250-L285).
5. **Fin y error:** apagar el interruptor, vencer o salir borra la solicitud e intenta liberar la aserción. Desmontar el panel no la libera. Si macOS no confirma su liberación o la verificación es inconclusa, la UI señala atención en lugar de afirmar éxito. El controlador no adquiere otra mientras conserva un ID pendiente. Fuentes: [`SessionController.swift:108–112`](../FaroFur/Core/SessionController.swift#L108-L112), [`SessionController.swift:204–210`](../FaroFur/Core/SessionController.swift#L204-L210), [`SessionController.swift:258–320`](../FaroFur/Core/SessionController.swift#L258-L320) y [ADR 0001](decisions/0001-asercion-local.md).

## Qué se guarda y quién es responsable

| Estado | Responsable | Al relanzar |
| --- | --- | --- |
| Duración elegida, hora/minuto y ocurrencia preferida, reglas de corriente y batería | [`Preferences.swift:32–59`](../FaroFur/Core/Preferences.swift#L32-L59) y [`Preferences.swift:80–94`](../FaroFur/Core/Preferences.swift#L80-L94): diccionario versionado de `UserDefaults` con valores predeterminados por campo. | Se recuperan opciones, no una sesión activa. |
| Solicitud, plazo confirmado, ID de aserción y estado del indicador | [`SessionController.swift:55–87`](../FaroFur/Core/SessionController.swift#L55-L87): estado en memoria; la aserción la gestiona macOS. | No se recuperan. |
| Registro y aprobación de apertura al iniciar sesión | [`LoginController.swift:24–55`](../FaroFur/Core/LoginController.swift#L24-L55) proyecta el estado de [`SystemLoginService.swift:3–19`](../FaroFur/Platform/SystemLoginService.swift#L3-L19); macOS es la fuente de verdad. | Se consulta al sistema; no activa vigilia ni abre el panel. |

## Riesgos y verificación pendiente

- **Compatibilidad real:** el mínimo de compilación y el binario universal no demuestran comportamiento en Intel ni macOS 13. El [protocolo de validación](../docs/validacion.md) separa resultados históricos, sonda y pruebas de hardware/UX pendientes.
- **Alimentación:** el comportamiento ante IOPS sin observación o UPS es conservador. Hace falta una prueba real para caracterizar esos escenarios; no implica que haya una aserción de pantalla ni un fallo de red.
- **Identidad de la app:** el ID del prototipo está en [`project.yml:23–26`](../project.yml#L23-L26). Cambiarlo afecta preferencias e ítems de inicio; resolverlo antes de probar una actualización instalada o distribuir. Véase el [plan de distribución](../docs/distribucion.md).

Para encontrar archivos usa el [mapa auxiliar del Navigator](../.navigator/module-map.json). El [índice de documentación](../docs/README.md) separa uso, decisiones, validación y distribución.
