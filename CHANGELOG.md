# Cambios de FaroFur

## 0.3.0 — 2026-12-22

- El panel muestra la versión y el número de compilación instalados.
- Las compilaciones con el canal firmado pueden instalar actualizaciones desde el panel, tras la confirmación del usuario. Las compilaciones sin ese canal mantienen la descarga manual.

## 0.2.1 — 2026-12-22

- Corrige «Iniciar al abrir sesión»: si macOS todavía no encuentra el ítem, FaroFur permite solicitar el registro desde el interruptor en vez de bloquearlo.
- Si macOS no confirma el registro, FaroFur lo indica sin mostrar el inicio automático como activado.

## 0.2.0 — 2026-12-22

- Nueva opción «Buscar actualizaciones» en el panel del menú: avisa si hay una versión más reciente publicada en GitHub y abre la release para instalarla manualmente, sin auto-reemplazo silencioso.
- «Acerca de FaroFur ↗» abre ahora el repositorio público en GitHub.

## 0.1.0 — 2026-12-22

- App nativa de menú con faro y estado verde, amarillo o gris, distinguibles también por símbolo y texto.
- Prevención del reposo por inactividad con IOKit, reglas de corriente y batería, y duraciones indefinida, de una hora o hasta una hora local confirmada.
- Preferencias locales e inicio de sesión opcional sin restaurar la solicitud. Primera publicación pública en GitHub.
- Proyecto Xcode, assets propios, XCTest sin aplicación anfitriona y verificación local Debug/Release.
