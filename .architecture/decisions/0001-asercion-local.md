# ADR 0001: Aserción local única para el reposo por inactividad

- **Estado:** implementada en el prototipo; documentada retrospectivamente.
- **Fecha de documentación:** 2026-12-22. No consta fecha original de adopción en Git.

## Contexto

FaroFur debe evitar el reposo automático por inactividad sin interferir con el protector, la pantalla o el bloqueo. Debe conservar la solicitud mientras una regla de energía la mantiene en pausa. El estado que muestra la UI no puede depender solo de la posición del interruptor: adquirir, verificar o liberar una aserción puede fallar.

## Decisión

Usar IOKit con el tipo `PreventUserIdleSystemSleep` y sin timeout del sistema. El controlador mantiene como máximo un ID de aserción propio a la vez y gestiona los plazos en la app, separados del ciclo de vida del ID. Ante evidencia ambigua conserva el ID para reconciliarlo, en lugar de abrir otro. Si se confirma que el ID ya no existe, descarta la referencia y solo vuelve a adquirir si la solicitud sigue vigente y la política lo permite.

Evidencia: [`NativePower.swift:6–44`](../../FaroFur/Platform/NativePower.swift#L6-L44) y [`SessionController.swift:250–328`](../../FaroFur/Core/SessionController.swift#L250-L328).

## Alternativas de diseño

No se documenta una evaluación histórica de alternativas. Una aserción de pantalla no cumpliría el límite del producto. Delegar todo el vencimiento a un timeout de IOKit tampoco representaría por sí solo un plazo de usuario que continúa mientras la aserción está liberada por una pausa.

## Consecuencias

- La UI puede diferenciar solicitud, vigilia confirmada y atención; el controlador puede volver a adquirir tras una pausa solo si aún corresponde.
- El controlador debe cancelar y reprogramar vencimientos, reconciliar al despertar e informar cuando no puede confirmar una liberación. El faro no es una garantía de vigilia absoluta ni un indicador de conectividad.
- Los [tests de sesión](../../FaroFurTests/SessionControllerTests.swift#L246-L329) modelan errores, verificación y ciclos repetidos. La sonda y el protocolo en [validación](../../docs/validacion.md) distinguen comprobación IOKit y comportamiento real de la app.
