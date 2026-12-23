# Distribución y actualizaciones de FaroFur

FaroFur se distribuye mediante [GitHub Releases](https://github.com/furthurr/FaroFur/releases). El paquete de `v0.3.0` (compilación 4) se preparó con firma Developer ID, ticket de notarización adjunto y canal firmado de Sparkle. Conserva el [aviso MIT del proyecto](../LICENSE) y el aviso de terceros de Sparkle que incluye el bundle. No subas credenciales, archivos de compilación ni artefactos de prueba al árbol Git.

La [validación de v0.3.0](validacion.md#evidencia-de-v030-compilación-4) registra una instalación manual funcional en Intel, reportada por el usuario. No sustituye la prueba de actualización desde la app ni la comprobación de compatibilidad con el mínimo de macOS.

1. Verificar que el código, la versión y el binario corresponden a la entrega aprobada y que el remoto apunta al repositorio oficial.
2. Comprobar qué verificaciones pasaron en local y en GitHub Actions. Distinguir un fallo de compilación o de pruebas de un trabajo que no llegó a ejecutarse por falta de runner.
3. Aplicar SemVer (`0.1.0` prototipo, `0.2.0` MVP, `1.0.0-rc.1` candidata). Mantener `MARKETING_VERSION`, el número de compilación creciente, las notas y la etiqueta anotada `vX.Y.Z` sobre el commit probado. Para candidatas, el sufijo vive en etiqueta y notas; el valor de bundle permanece numérico. No reemplazar artefactos de etiquetas publicadas.
4. Para distribución directa, archivar con Developer ID Application, Hardened Runtime y sello de tiempo. Enviar a Apple mediante `notarytool` o **Xcode → Organizer → Distribute App → Direct Distribution**. Confirmar la aceptación, adjuntar y validar el ticket con `stapler` en **la app exportada que se va a distribuir**, comprobar la firma y Gatekeeper, crear el ZIP definitivo y calcular su SHA-256. Un estado aceptado en Organizer no sustituye la validación del archivo final.
5. En otra Mac compatible, verificar descarga con cuarentena, Gatekeeper, apertura, actualización y desinstalación, preferencias, ítem de inicio y que la aserción desaparece al salir. Solo con aprobación publicar notas, artefacto, suma, compatibilidad, límites y enlace a la entrega anterior.

Si aparece una regresión: detener distribución, advertir en notas, desactivar y cerrar FaroFur y verificar que libera. Volver al paquete previo verificado si entiende las preferencias actuales; de lo contrario dejar la utilidad cerrada. Revertir el cambio en Git y repetir la validación para una versión nueva.

## Actualizaciones desde la app

La compilación de distribución incluye el canal de Sparkle. Las compilaciones sin clave pública conservan la comprobación manual de GitHub. No generes ni publiques un appcast de producción con artefactos de prueba.

1. El responsable de distribución provisiona una clave de Sparkle con la herramienta oficial `generate_keys` y conserva la privada en el Llavero. Solo la **pública** se embebe en `Info.plist` mediante el ajuste de Xcode `FAROFUR_SPARKLE_PUBLIC_KEY`. No se guardan claves privadas ni credenciales en el repositorio.
2. Archiva y exporta con Developer ID mediante Xcode, verificando la firma del bundle y sus componentes Sparkle. Conserva el nombre de la app y el identificador del bundle respecto de la versión que se actualiza. Notariza, adjunta el ticket y crea el ZIP final antes de firmarlo para Sparkle.
3. Genera el [appcast firmado](https://sparkle-project.org/documentation/publishing/) con las herramientas oficiales. Incluye `sparkle:bundleIdentifier` con el ID de la app, el número de compilación creciente como `sparkle:version`, la versión visible como `sparkle:shortVersionString`, el mínimo de macOS, y la URL HTTPS del ZIP de la release exacta. El appcast y el ZIP deben estar firmados; si hay notas externas, también deben estar firmadas. No edites los archivos firmados.
4. Antes de publicar, prueba en otra Mac una compilación anterior con la misma clave pública contra un canal de prueba: acepta la actualización, comprueba la nueva versión tras relanzar y que se conservan preferencias e inicio de sesión. Prueba también el rechazo de un paquete sin firma válida. Publica primero el ZIP definitivo en GitHub y después el appcast firmado en `updates/appcast.xml` de `main`.

Quienes tengan `v0.2.1` o anterior deberán instalar manualmente el ZIP de distribución de `v0.3.0` una vez. Las siguientes actualizaciones podrán hacerse dentro de FaroFur tras confirmarlas en el panel. No se instala en segundo plano ni sin confirmación.

### Preparación del Llavero

Desde la raíz del repositorio, después de `bash scripts/ci.sh`, el responsable de distribución configura una vez los dos elementos del Llavero:

```sh
.build/xcode/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account FaroFur
xcrun notarytool store-credentials FaroFur --apple-id 'TU_APPLE_ID' --team-id 'TU_TEAM_ID'
```

Introduce la contraseña específica de app solo cuando `notarytool` la pida. No la pases como argumento ni la compartas. Para la compilación usa la clave pública que devuelve `generate_keys --account FaroFur -p`; para notarizar usa `notarytool submit --keychain-profile FaroFur --wait`. El certificado Developer ID firma el código, pero no sustituye el perfil de notarización ni la clave de Sparkle.

Con el ZIP **final** ya notarizado y el ticket adjunto a la app antes de empaquetar, genera el catálogo en un directorio que contenga solo ese ZIP. Sustituye `vX.Y.Z` por el tag exacto:

```sh
.build/xcode/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast \
  --account FaroFur --maximum-deltas 0 \
  --download-url-prefix 'https://github.com/furthurr/FaroFur/releases/download/vX.Y.Z/' \
  -o appcast.xml RUTA_DEL_DIRECTORIO
```

No publiques si el catálogo no contiene la firma del feed, la firma del ZIP, el identificador de FaroFur y la URL exacta del artefacto. El generador toma el identificador y los requisitos de firma del `Info.plist` del binario, no de los ajustes de tu copia local del proyecto.
