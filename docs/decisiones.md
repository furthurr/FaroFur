# Decisiones del prototipo

Para el mapa de componentes y el flujo de ejecución, consulta [Arquitectura](../.architecture/README.md). La decisión de mantener una única aserción se desarrolla en el [ADR 0001](../.architecture/decisions/0001-asercion-local.md).

| Decisión | Implementación y motivo |
| --- | --- |
| Panel nativo | `FaroFur/UI/FaroStatusItem.swift` ancla `NSPopover` a `NSStatusItem`; su único contenido es SwiftUI (`ControlPanel.swift`). Dibuja el faro como plantilla del sistema y la insignia aparte para conservar el color y el símbolo sin depender del tintado de `MenuBarExtra`. No hay Dock ni una segunda interfaz. |
| Accesibilidad | Etiqueta y valor del botón AppKit, texto de estado en el panel y marcas ✓ / ! / − independientes del color. Controles del sistema, colores semánticos, respeto a reducción de movimiento y sin anuncios cada minuto. El recorrido de foco, el contraste y VoiceOver se comprueban en hardware. |
| Energía | `FaroFur/Core/SessionController.swift` serializa las decisiones en `MainActor`; `FaroFur/Platform/NativePower.swift` es el adaptador IOKit. Aserción única sin timeout del sistema: la app dirige el vencimiento y la liberación. Se verifica el ID al despertar y antes de reintentar una liberación dudosa; no se duplica por eventos repetidos. |
| Fuente y batería | IOPS entrega eventos y la fuente que abastece al equipo. Los accesorios identificados se ignoran. Una lista incompleta no demuestra que no haya batería; corriente conocida basta para las reglas en ese instante. Si la observación no está disponible se pausa cuando hay reglas de energía habilitadas. Los umbrales 20/25 son provisionales. |
| Plazos | `FaroFur/Core/Timing.swift`: una tarea cancelable con `ContinuousClock`, sin programar despertares ni temporizador para Indefinida. Los plazos civiles se resuelven estrictamente en calendario gregoriano y zona local, se revalidan al confirmar y retienen el instante. Los cambios civiles reprograman ese plazo, no la hora continua. El panel actualiza el texto por minuto solo mientras está montado. |
| Preferencias | `FaroFur/Core/Preferences.swift` valida un diccionario versionado en UserDefaults. Solo contiene duración, hora preferida, ocurrencia y dos reglas. Ni ID de aserción, ni inicio automático duplicado en disco, ni historial, ni datos de red. La aprobación de inicio automático pertenece a `SMAppService`; arranque siempre en gris. |
| Identidad | `org.farofur.prototype` y macOS 13.0 se usan provisionalmente. Confirmar ID definitivo **antes** de probar una actualización instalada o distribuir: cambiarlo cambia el dominio de preferencias y la identidad del ítem de inicio. |
| Empaquetado | Release universal; no se elige licencia, titularidad, visibilidad, URL ni identidad de firma en esta fase. El arte original está en el catálogo de assets y en `docs/artwork/`; no se usó la maqueta privada. |

No se añade telemetría, cliente de red, helper, LaunchAgent ni permisos adicionales. Si se confirma el repositorio oficial, completar `ControlPanel.repositoryURL` y comprobar el enlace con el público previsto.
