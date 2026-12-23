#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd -P)"
entry="$root/scripts/package-macos.sh"
tmp="${TMPDIR:-/tmp}"
work="$(/usr/bin/mktemp -d "${tmp%/}/farofur-test-zip.XXXXXX")"
trap '/bin/rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

reject() {
    local expected="$1"
    shift
    if /bin/bash "$entry" "$@" > "$work/rejection.log" 2>&1; then
        printf 'Se esperaba rechazo: %s\n' "$*" >&2
        exit 1
    fi
    if ! /usr/bin/grep -F -- "$expected" "$work/rejection.log"; then
        /bin/cat "$work/rejection.log" >&2
        printf 'Motivo de rechazo inesperado; se esperaba: %s\n' "$expected" >&2
        exit 1
    fi
}

previous="$work/oficial.zip"
sha=434bdfc8cf2b46f652b53b3702c6bc9617ec2225d2e7c9bcffc4d50c33bc0a55
/usr/bin/curl --fail --silent --show-error --location --max-time 90 --output "$previous" \
    https://github.com/furthurr/FaroFur/releases/download/v0.4.0/FaroFur-0.4.0-macOS.zip
printf '%s  %s\n' "$sha" "$previous" | /usr/bin/shasum -a 256 -c
reject 'unzip: AppleDouble interno:' validate "$previous"

# Solo la extracción válida de ditto se usa como origen; nunca se limpia ni se vuelve a firmar.
source="$(/usr/bin/mktemp -d "$work/origen limpio.XXXXXX")"
/usr/bin/ditto -x -k "$previous" "$source"
app="$source/FaroFur.app"
[[ "$(/usr/bin/plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" == 6 ]]
output="$work/artefacto final.zip"
/bin/bash "$entry" create "$app" "$output"
/bin/bash "$entry" validate "$output"

before="$(/usr/bin/shasum -a 256 < "$output")"
reject 'Ya existe la salida:' create "$app" "$output"
[[ "$before" == "$(/usr/bin/shasum -a 256 < "$output")" ]]
reject 'La salida no puede estar dentro de la app' create "$app" "$app/interno.zip"
[[ ! -e "$app/interno.zip" ]]
TMPDIR="$app/Contents" reject 'TMPDIR no puede estar dentro de la app' create "$app" "$work/no-creado.zip"
[[ ! -e "$work/no-creado.zip" ]]

# Solo se alteran copias de prueba; no se reemplazan los verificadores del CLI.
bad="$(/usr/bin/mktemp -d "$work/alterado.XXXXXX")"
/usr/bin/ditto "$app" "$bad/FaroFur.app"
altered="$bad/FaroFur.app"
sidecar="$altered/Contents/Resources/._regresion"
printf 'AppleDouble simulado\n' > "$sidecar"
reject 'Origen: AppleDouble interno:' create "$altered" "$work/no-creado.zip"
[[ ! -e "$work/no-creado.zip" ]]
/bin/rm "$sidecar"

link="$altered/Contents/Frameworks/Sparkle.framework/Resources"
target="$(/usr/bin/readlink "$link")"
/bin/rm "$link"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$altered" "$work/sin-enlace.zip"
reject 'symlink de Sparkle ausente o roto: Resources' validate "$work/sin-enlace.zip"
/bin/ln -s "$target" "$link"

printf 'Recurso añadido después de firmar\n' > "$altered/Contents/Resources/regresion-sin-sellar.txt"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$altered" "$work/sin-sello.zip"
reject 'unzip: codesign --verify --deep --strict rechazó el bundle.' validate "$work/sin-sello.zip"
/usr/bin/grep -F 'regresion-sin-sellar.txt' "$work/rejection.log"
reject 'Origen: codesign --verify --deep --strict rechazó el bundle.' create "$altered" "$work/no-creado.zip"
[[ ! -e "$work/no-creado.zip" ]]

printf '%s  %s\n' "$sha" "$previous" | /usr/bin/shasum -a 256 -c
printf 'Regresiones de empaquetado macOS superadas.\n'
