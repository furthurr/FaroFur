# Distribución y actualizaciones de FaroFur

FaroFur se distribuye mediante [GitHub Releases](https://github.com/furthurr/FaroFur/releases). El paquete de `v0.3.0` (compilación 4) se preparó con firma Developer ID, ticket de notarización adjunto y canal firmado de Sparkle. Conserva el [aviso MIT del proyecto](../LICENSE) y el aviso de terceros de Sparkle que incluye el bundle. No subas credenciales, archivos de compilación ni artefactos de prueba al árbol Git.

La [validación de v0.3.0](validacion.md#evidencia-de-v030-compilación-4) registra una instalación manual funcional en Intel, reportada por el usuario. No sustituye la prueba de actualización desde la app ni la comprobación de compatibilidad con el mínimo de macOS.

1. Verificar que el código, la versión y el binario corresponden a la entrega aprobada y que el remoto apunta al repositorio oficial.
2. Comprobar qué verificaciones pasaron en local y en GitHub Actions. Distinguir un fallo de compilación o de pruebas de un trabajo que no llegó a ejecutarse por falta de runner.
3. Aplicar SemVer (`0.1.0` prototipo, `0.2.0` MVP, `1.0.0-rc.1` candidata). Mantener `MARKETING_VERSION`, el número de compilación creciente, las notas y la etiqueta anotada `vX.Y.Z` sobre el commit probado. Para candidatas, el sufijo vive en etiqueta y notas; el valor de bundle permanece numérico. No reemplazar artefactos de etiquetas publicadas.
4. Para distribución directa, archivar con Developer ID Application, Hardened Runtime y sello de tiempo. Enviar a Apple mediante `notarytool` o **Xcode → Organizer → Distribute App → Direct Distribution**. Confirmar la aceptación y adjuntar el ticket a **la app exportada que se va a distribuir**. Usar obligatoriamente `scripts/package-macos.sh create` y `validate` para el ZIP definitivo; registrar SHA-256 y tamaño en bytes. La aceptación de Apple no sustituye las dos extracciones del archivo final.
5. En otra Mac compatible, verificar descarga con cuarentena, Gatekeeper, apertura, actualización y desinstalación, preferencias, ítem de inicio y que la aserción desaparece al salir. Solo con aprobación publicar notas, artefacto, suma, compatibilidad, límites y enlace a la entrega anterior.

Si aparece una regresión: detener distribución, advertir en notas, desactivar y cerrar FaroFur y verificar que libera. Volver al paquete previo verificado si entiende las preferencias actuales; de lo contrario dejar la utilidad cerrada. Revertir el cambio en Git y repetir la validación para una versión nueva.

## Fase 1 — Planeación y reglas preventivas del ZIP macOS

- **Evidencia previa (Air, macOS 26.3):** el ZIP oficial de `v0.4.0` (build 6, SHA-256 `434bdfc8cf2b46f652b53b3702c6bc9617ec2225d2e7c9bcffc4d50c33bc0a55`) dejó 126 archivos `._*` dentro de `FaroFur.app` con `unzip`; la verificación rechazó `Sparkle.framework` por contenidos sin sellar. `ditto -x -k` extrajo una copia válida.
- **Preparación:** partir de una `FaroFur.app` limpia, ya firmada con Developer ID y con ticket adjunto. Empaquetar con `ditto -c -k --sequesterRsrc --keepParent` sin modificar la app ni sobrescribir ZIP existentes. Se permiten metadatos en `__MACOSX`, no AppleDouble dentro del bundle.
- **Criterio de salida:** extraer el mismo ZIP definitivo en dos temporales independientes con `unzip` y `ditto -x -k`. En ambas copias exigir symlinks intactos, cero AppleDouble internos, Developer ID, `codesign --verify --deep --strict`, Gatekeeper (`spctl`) y ticket válido (`stapler validate`). Si falla un control, detenerse y no promover el ZIP. Cubrir aceptación y rechazo con pruebas de artefacto; la fixture anterior y cualquier ZIP derivado son solo de prueba.
- **Límite:** esta fase no firma, notariza ni publica, y no cambia la app, el catálogo ni versiones.

Desde la raíz del repositorio, con una app exportada y ya sellada:

```sh
bash scripts/package-macos.sh create RUTA/FaroFur.app RUTA/FaroFur-macOS.zip
bash scripts/package-macos.sh validate RUTA/FaroFur-macOS.zip
```

`create` entrega el ZIP y su SHA-256 solo después de validar ambas extracciones. `validate` repite ese control sobre un ZIP propio de distribución. `bash scripts/test-package-macos.sh` descarga la fixture oficial de build 6 a un temporal, verifica su SHA-256 antes de usarla, prueba el rechazo y el reempaquetado y borra todos los artefactos de prueba al salir. Requiere macOS y las herramientas de línea de comandos de Xcode.

## Fase 2 — Distribución y promoción

Usar la misma identidad de distribución, identificador de app, clave pública de Sparkle y URL de canal que en build 5. Firmar con Sparkle **los bytes del ZIP final ya validado** y generar un catálogo firmado de prueba, aislado y sin deltas. Verificar ambas firmas, versiones, identificador, tamaño y URL HTTPS exacta del asset. No editar el ZIP ni el catálogo firmados; si cambian los bytes del ZIP, detener la entrega, sin sustituir artefactos ya publicados.

Si pasa CI y pasan todos los controles del artefacto, publicar solo una **prerelease**, sin marcarla como latest, con el ZIP y su archivo SHA-256. Volver a descargar el asset y compararlo byte a byte con el ZIP firmado; contrastar el tamaño, la suma y la URL con la evidencia local y el catálogo. Mantener el catálogo aislado hasta superar la prueba física. Servirlo mediante HTTP en la interfaz de bucle local o mediante HTTPS. Sparkle rechaza `file://` con el código 2001. Pasar la URL solo al proceso de prueba y cerrar el servidor al terminar. Una vez comprobada la [actualización física](validacion.md#actualización-041-build-7), promover la release y copiar el catálogo firmado exacto a `updates/appcast.xml`. Comprobar la URL pública y ambas firmas con el modo `promoted`.

## Actualizaciones desde la app

La compilación de distribución incluye el canal de Sparkle. Las compilaciones sin clave pública conservan la comprobación manual de GitHub. No generes ni publiques un appcast de producción con artefactos de prueba.

1. El responsable de distribución provisiona una clave de Sparkle con la herramienta oficial `generate_keys` y conserva la privada en el Llavero. Solo la **pública** se embebe en `Info.plist` mediante el ajuste de Xcode `FAROFUR_SPARKLE_PUBLIC_KEY`. No se guardan claves privadas ni credenciales en el repositorio.
2. Archiva y exporta con Developer ID mediante Xcode, verificando la firma del bundle y sus componentes Sparkle. Conserva el nombre de la app y el identificador del bundle respecto de la versión que se actualiza. Notariza, adjunta el ticket y crea y valida el ZIP final con `scripts/package-macos.sh` antes de firmarlo para Sparkle.
3. Genera el [appcast firmado](https://sparkle-project.org/documentation/publishing/) con las herramientas oficiales. Incluye `sparkle:bundleIdentifier` con el ID de la app, el número de compilación creciente como `sparkle:version`, la versión visible como `sparkle:shortVersionString`, el mínimo de macOS, y la URL HTTPS del ZIP de la release exacta. El appcast y el ZIP deben estar firmados; si hay notas externas, también deben estar firmadas. No edites los archivos firmados.
4. Antes de promover, prueba en otra Mac una compilación anterior con la misma clave pública contra un canal de prueba: acepta la actualización, comprueba la nueva versión tras relanzar y que se conservan preferencias e inicio de sesión. Prueba también el rechazo de un paquete sin firma válida. Sigue el gate de cierre: primero el asset de GitHub, después el appcast firmado en `updates/appcast.xml` de `main` en el mismo ciclo de promoción.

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

## Gate de cierre de release y feed Sparkle

Una publicación en GitHub no completa el ciclo. Sin prueba física satisfactoria, deja únicamente una **prerelease pendiente de promoción** y un catálogo aislado; no cambies el feed público. Con la prueba aprobada, actualiza el feed firmado en el mismo ciclo de promoción y verifica la URL pública sin caché. Si aún sirve la entrada anterior, si los bytes no coinciden o si falla cualquier firma, no declares completada la release.

Ejecuta `scripts/package-macos.sh validate` sobre el ZIP final. Usa también el verificador siguiente (Python 3, macOS y las herramientas oficiales Sparkle de Xcode). El `Info.plist` de referencia debe venir de una build anterior de distribución verificada, no de la candidata. El checksum debe nombrar exactamente el ZIP distribuido.

```sh
python3 scripts/verify-release.py local \
  --zip RUTA/FaroFur-0.4.1-macOS.zip --checksum RUTA/FaroFur-0.4.1-macOS.zip.sha256 \
  --appcast RUTA/appcast.xml --reference-plist REFERENCIA/FaroFur.app/Contents/Info.plist \
  --sparkle-bin .build/xcode/SourcePackages/artifacts/sparkle/Sparkle/bin \
  --tag v0.4.1 --version 0.4.1 --build 7
```

- **`local` antes de publicar:** compara los metadatos extraídos del ZIP con la versión/build esperados, el identificador y la clave pública de referencia. Comprueba nombre, checksum, tamaño, URL HTTPS derivada del tag y entrada del appcast; Sparkle verifica ambas firmas con la cuenta almacenada `FaroFur`.
- **`published --commit SHA_COMPLETO` después de publicar la prerelease:** además comprueba que el tag oficial apunta al commit esperado y que la release devuelve el ZIP y su checksum en las URLs exactas. Descarga ambos, compara bytes con los locales y exige que la release siga siendo prerelease. No consulta ni actualiza el feed público.
- **`promoted --commit SHA_COMPLETO` tras la promoción autorizada:** comprueba los mismos assets y exige una release que ya no sea prerelease. Consulta el `SUFeedURL` público con `Cache-Control: no-cache` y un parámetro único; exige que el feed recibido tenga como build más reciente la esperada y vuelva a superar la validación de firmas y del asset. Conserva la salida de los tres controles y la evidencia de la prueba física.
