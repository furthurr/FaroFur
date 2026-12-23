# Cambios de FaroFur

## 0.4.1 — 2026-12-22

- Corrige el empaquetado macOS: el ZIP de build 6 dejaba metadatos AppleDouble dentro de Sparkle al extraer con `unzip`, invalidando la firma de la copia extraída.
- Exige comprobar el mismo ZIP definitivo por separado con `unzip` y `ditto`, con symlinks intactos, sin AppleDouble internos y con firma Developer ID, Gatekeeper y ticket válidos antes de firmar los bytes finales para Sparkle.
- Mueve el consejo de ventilación y corriente al encabezado del panel, debajo del estado y su duración cuando se muestra. Es una recomendación general, no un cambio en las reglas de energía ni en el modo de tapa cerrada.
- Build 7 candidata, sin cambios en la lógica de FaroFur ni en el canal público. Pendiente la actualización física desde build 5 antes de promoverla a estable.

## 0.4.0-experimental.2 — 2026-12-22

- Corrige el estado con la tapa abierta: si el override de tapa cerrada aún no está confirmado, ya no se presenta como error mientras la protección por inactividad sí está activa. Con la tapa cerrada o desconocida, el fallo sigue visible; igual que una restauración no confirmada.
- Retira la instrucción de bloqueo manual. El texto bajo el interruptor es solo «Mantén la Mac ventilada y conectada a la corriente.».
- El modo sigue siendo experimental, manual por sesión y solo con corriente alterna. La prueba física inicial se hizo en una Mac; no se garantiza en otros modelos ni sin monitor externo.

## 0.4.0-experimental.1 — 2026-12-22

- Añade un modo experimental de tapa cerrada para portátiles Mac. Está desactivado por defecto, se habilita manualmente para cada sesión y solo actúa con alimentación de corriente alterna (CA).
- El modo aún no se ha validado físicamente. No se garantiza que la Mac siga despierta con la tapa cerrada ni que funcione sin monitor externo. Mantén la Mac sobre una superficie ventilada y no la guardes en una funda o mochila mientras pueda seguir despierta.
- La compilación 5 sigue disponible en GitHub como pre-release. También se ofrece mediante «Buscar actualizaciones» en Sparkle, con confirmación del usuario y sin instalación automática.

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
