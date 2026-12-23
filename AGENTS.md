<!-- ai-agents-kit:documentation:start -->
## Documentación de FaroFur

| Entrada | Para qué sirve | Quién la mantiene |
| --- | --- | --- |
| [README.md](README.md) e [índice de `docs/`](docs/README.md) | Uso, compilación y acceso a decisiones, validación y distribución. | Mantenimiento documental. |
| [`.architecture/README.md`](.architecture/README.md) | Límites, flujo de ejecución y decisiones de arquitectura. | Mantenimiento de arquitectura (`architecture`). |
| [`.navigator/ai-context.md`](.navigator/ai-context.md) y [mapa](.navigator/module-map.json) | Índices auxiliares para localizar módulos, pruebas y puntos de entrada. | Mantenimiento de índices (`project-navigator`). |

Para confirmar el comportamiento, revisa [`FaroFur/`](FaroFur/), [`FaroFurTests/`](FaroFurTests/) y el [proyecto Xcode](FaroFur.xcodeproj/). Los índices no sustituyen esas fuentes. La [guía de validación](docs/validacion.md) distingue evidencia registrada de pruebas pendientes.

Al cambiar un comportamiento, actualiza la guía que lo explica. Si cambian los límites, puntos de entrada o dependencias, revisa también arquitectura y navegación. No registres un commit como referencia del índice si deja fuera cambios locales relevantes.
<!-- ai-agents-kit:documentation:end -->

## Cierre de releases

No cierres una release de GitHub sin actualizar y comprobar el feed público de Sparkle en el mismo ciclo. Verifica el ZIP y el appcast con el [gate de distribución](docs/distribucion.md#gate-de-cierre-de-release-y-feed-sparkle) antes de publicar y después contra los bytes descargados; tras promover, consulta además el feed público sin caché y exige la entrada del asset real. Si falta la prueba física, solo se permite una **prerelease explícitamente pendiente de promoción**: no cambies el feed público ni declares completada la release.
