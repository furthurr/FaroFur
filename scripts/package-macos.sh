#!/bin/bash
set -euo pipefail

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

if [[ $# == 3 && $1 == create ]]; then
    app="${2%/}"
    zip="$3"
elif [[ $# == 2 && $1 == validate ]]; then
    zip="$2"
else
    printf 'Uso:\n  bash scripts/package-macos.sh create RUTA/FaroFur.app SALIDA.zip\n  bash scripts/package-macos.sh validate ARCHIVO.zip\n' >&2
    exit 2
fi

[[ "$(/usr/bin/uname -s)" == Darwin ]] || fail 'Se requiere macOS.'
[[ "$zip" == *.zip ]] || fail 'Se requiere una ruta con extensión .zip.'
[[ "$zip" == /* ]] || zip="$PWD/$zip"
# No permitir opciones implícitas ni sobrescritura al extraer con Info-ZIP.
unset UNZIP UNZIPOPT
umask 077
work=''
stage=''
cleanup() {
    if [[ -n "$work" ]]; then /bin/rm -rf "$work"; fi
    if [[ -n "$stage" ]]; then /bin/rm -rf "$stage"; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
tmp="${TMPDIR:-/tmp}"
[[ "$tmp" == /* ]] || fail 'TMPDIR debe ser absoluto.'
tmp="$(cd "$tmp" && pwd -P)" || fail 'No se pudo localizar TMPDIR.'

outside_source() {
    local dir="$1"
    # -ef también detecta alias de ruta en volúmenes que ignoran mayúsculas.
    while [[ "$dir" != / ]]; do
        [[ ! "$dir" -ef "$app" ]] || return 1
        dir="${dir%/*}"
        dir="${dir:-/}"
    done
}

check_bundle() {
    local bundle="$1" label="$2" apple_double framework path
    [[ -d "$bundle" && ! -L "$bundle" ]] || fail "$label: falta el directorio FaroFur.app."
    apple_double="$(/usr/bin/find "$bundle" -name '._*' -print -quit)" ||
        fail "$label: no se pudo inspeccionar el bundle."
    [[ -z "$apple_double" ]] || fail "$label: AppleDouble interno: ${apple_double#"$bundle"/}"

    framework="$bundle/Contents/Frameworks/Sparkle.framework"
    for path in Versions/Current Sparkle Resources Autoupdate Updater.app XPCServices; do
        [[ -L "$framework/$path" && -e "$framework/$path" ]] ||
            fail "$label: symlink de Sparkle ausente o roto: $path"
    done

    /usr/bin/codesign --verify --deep --strict --verbose=2 "$bundle" ||
        fail "$label: codesign --verify --deep --strict rechazó el bundle."
    /usr/bin/codesign --verify -R='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$bundle" ||
        fail "$label: se requiere firma Developer ID Application."
    /usr/sbin/spctl --assess --type execute --verbose=2 "$bundle" ||
        fail "$label: Gatekeeper (spctl) rechazó el bundle."
    /usr/bin/xcrun stapler validate "$bundle" ||
        fail "$label: stapler no pudo validar el ticket adjunto."
    printf '%s: firma Developer ID, Gatekeeper y ticket válidos; sin AppleDouble internos.\n' "$label"
}

compare_links() {
    local a="$1" b="$2" link rel target other
    /usr/bin/find "$a" -type l -print0 > "$work/links" || fail 'No se pudieron listar los symlinks.'
    while IFS= read -r -d '' link; do
        rel="${link#"$a"/}"
        [[ -e "$link" && -L "$b/$rel" && -e "$b/$rel" ]] ||
            fail "Symlink ausente o roto al comparar bundles: $rel"
        # El sufijo preserva saltos de línea finales en el destino.
        target="$(/usr/bin/readlink "$link" && printf '.')" &&
            other="$(/usr/bin/readlink "$b/$rel" && printf '.')" ||
            fail "No se pudo leer el symlink: $rel"
        [[ "$target" == "$other" ]] || fail "El destino del symlink cambió: $rel"
    done < "$work/links"
}

check_zip() {
    local archive="$1" reference="$2" extract_unzip extract_ditto
    extract_unzip="$(/usr/bin/mktemp -d "$work/unzip.XXXXXX")" || fail 'No se pudo crear el temporal de unzip.'
    extract_ditto="$(/usr/bin/mktemp -d "$work/ditto.XXXXXX")" || fail 'No se pudo crear el temporal de ditto.'
    /usr/bin/unzip -q "$archive" -d "$extract_unzip" </dev/null || fail 'Falló la extracción con unzip.'
    /usr/bin/ditto -x -k "$archive" "$extract_ditto" || fail 'Falló la extracción con ditto -x -k.'
    check_bundle "$extract_unzip/FaroFur.app" unzip
    check_bundle "$extract_ditto/FaroFur.app" ditto

    # Comparar todos los enlaces (en ambos sentidos), no solo los obligatorios de Sparkle.
    [[ -n "$reference" ]] || reference="$extract_unzip/FaroFur.app"
    compare_links "$reference" "$extract_ditto/FaroFur.app"
    compare_links "$extract_ditto/FaroFur.app" "$reference"
    if [[ "$reference" != "$extract_unzip/FaroFur.app" ]]; then
        compare_links "$reference" "$extract_unzip/FaroFur.app"
        compare_links "$extract_unzip/FaroFur.app" "$reference"
    fi
    printf 'Symlinks intactos en ambas extracciones.\n'
}

if [[ "$1" == create ]]; then
    [[ "$app" == /* ]] || app="$PWD/$app"
    [[ "${app##*/}" == FaroFur.app ]] || fail 'La app de origen debe llamarse FaroFur.app.'
    parent="$(cd "${zip%/*}/" && pwd -P)" || fail 'El directorio de salida debe existir.'
    zip="${parent%/}/${zip##*/}"
    [[ ! -e "$zip" && ! -L "$zip" ]] || fail "Ya existe la salida: $zip"
    outside_source "$parent" || fail 'La salida no puede estar dentro de la app de origen.'
    outside_source "$tmp" || fail 'TMPDIR no puede estar dentro de la app de origen.'
    check_bundle "$app" Origen
else
    [[ -f "$zip" && ! -L "$zip" ]] || fail 'Se requiere un archivo ZIP regular.'
fi

work="$(/usr/bin/mktemp -d "${tmp%/}/farofur-zip.XXXXXX")" || fail 'No se pudo crear el temporal de validación.'
if [[ "$1" == create ]]; then
    stage="$(/usr/bin/mktemp -d "${parent%/}/.farofur-zip.XXXXXX")" ||
        fail 'No se pudo crear el temporal en el directorio de salida.'
    candidate="$stage/FaroFur.zip"
    /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$candidate" ||
        fail 'No se pudo crear el ZIP con ditto.'
    check_zip "$candidate" "$app"
    digest="$(/usr/bin/shasum -a 256 < "$candidate")" || fail 'No se pudo calcular el SHA-256.'
    # link(2) publica esos mismos bytes sin reemplazar jamás una entrada existente.
    /usr/bin/perl -e 'link($ARGV[0], $ARGV[1]) or die "link: $!\n"' "$candidate" "$zip" ||
        fail "No se pudo colocar el ZIP sin sobrescribir: $zip"
    printf 'ZIP validado: %s\nSHA-256: %s\n' "$zip" "${digest%% *}"
else
    # Ambos extractores leen la misma copia privada, no dos aperturas de la ruta de entrada.
    /bin/cp "$zip" "$work/FaroFur.zip" || fail 'No se pudo copiar el ZIP para validarlo.'
    check_zip "$work/FaroFur.zip" ''
    printf 'ZIP validado: %s\n' "$zip"
fi
