#!/bin/bash
set -euo pipefail

if [[ "${1:-}" != --run || $# != 1 ]]; then
    printf 'Uso: bash scripts/check-native-assertion.sh --run\n'
    printf 'Crea y libera una aserción real en un proceso de prueba, 50 veces; no abre FaroFur ni fuerza reposo.\n'
    exit 2
fi

root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
mkdir -p .build
run="$(mktemp -d "$root/.build/native.XXXXXX")"
xcrun swiftc -swift-version 6 -module-cache-path "$root/.build/module-cache" -framework IOKit \
    FaroFur/Core/PowerPolicy.swift FaroFur/Core/Preferences.swift \
    FaroFur/Platform/NativePower.swift scripts/NativeAssertionProbe.swift -o "$run/NativeAssertionProbe"
"$run/NativeAssertionProbe" | tee "$run/result.log"
