# FaroFur — contexto rápido

FaroFur es una app local de la barra de menús de macOS que evita el reposo por inactividad del sistema mediante una aserción propia. No mantiene despierta la pantalla, no desbloquea la sesión ni comprueba servicios de red.

## Stack y entrada

- Swift 6; AppKit para el proceso y la barra de menús, SwiftUI para el panel, IOKit para energía y ServiceManagement para inicio de sesión.
- Punto de entrada: [`FaroFurApp.swift`](../FaroFur/FaroFurApp.swift). Se construye con el esquema `FaroFur` en [`FaroFur.xcodeproj`](../FaroFur.xcodeproj/); [`project.yml`](../project.yml) permite regenerarlo. App: macOS 13.0 como objetivo provisional; XCTest: macOS 14.0.

## Mapa rápido

- `FaroFur/Core/`: solicitud, aserción, política energética, reloj, preferencias y control de inicio de sesión.
- `FaroFur/Platform/`: adaptadores de energía e inicio de sesión de macOS.
- `FaroFur/UI/`: barra de menús, panel e indicadores de estado.
- `FaroFurTests/` y `scripts/`: pruebas unitarias, compilación y sonda IOKit opcional.
- Para dependencias y puntos de entrada por módulo: [`module-map.json`](module-map.json).

## Fuentes y límites

- [`README.md`](../README.md): requisitos, compilación y uso; [`docs/validacion.md`](../docs/validacion.md): evidencia y pruebas pendientes.
- [Arquitectura](../.architecture/README.md) para límites y flujos; [índice de guías](../docs/README.md) para decisiones y distribución.
- Al cambiar energía, distinguir la solicitud, la política y la evidencia sobre la aserción. Al cambiar el inicio de sesión, preservar el arranque sin solicitud.
- Capas 0–1 habilitadas; símbolos y grafo deshabilitados. El código y el proyecto Xcode son la fuente de verdad, no el índice.

## Meta

- Actualizado: 2026-12-22.
- Sin baseline Git: índice creado desde los archivos locales de un repositorio sin commits.
- Raíz: `.`. Generado por: `project-navigator bootstrap`.
