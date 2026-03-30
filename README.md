# Touchy

macOS menu-bar and Touch Bar app that monitors running `claude` CLI processes, shows real-time CPU activity, and lets you send keystrokes (Accept / Deny / free text) to the terminal hosting Claude.

## Requisitos

- macOS 13+
- Mac con Touch Bar fisica o Touch Bar simulada (Xcode Simulator)
- Claude Code CLI instalado y accesible en PATH

## Build

El sistema canonico de build es **Xcode** (`TouchClaude.xcodeproj`).

Para compilar y ejecutar los tests desde linea de comandos:

```bash
swift build
swift run TouchyTests
```

> **Nota:** `swift test` falla intencionadamente — el target de tests usa `.executableTarget` para funcionar sin Xcode instalado. Cuando Xcode esté disponible, cambiar a `.testTarget` en Package.swift. El comando correcto hasta entonces es `swift run TouchyTests`.

## Permisos

La app solicita permisos de **Accessibility** en el primer arranque. Es necesario para inyectar pulsaciones de tecla en la ventana del terminal que aloja el proceso `claude`.

## Estructura

| Directorio     | Contenido                                                        |
|----------------|------------------------------------------------------------------|
| `Sources/Core` | Logica pura sin dependencias de AppKit (estado, CPU, PID, config)|
| `Sources/App`  | Capa AppKit: menu bar, Touch Bar, monitor de proceso             |
| `Tests/`       | Suite de tests ejecutable via `swift run TouchyTests`            |
| `docs/`        | Architecture Decision Records (ADRs)                             |

## ADRs

- [ADR-001: No App Sandbox](docs/ADR-001-no-app-sandbox.md)
- [ADR-002: Private Touch Bar API](docs/ADR-002-private-touchbar-api.md)

## Release Notes

### v1.0.0 — 30 de marzo de 2026

Primera release pública de Touchy.

**Qué hace.** Touchy vive en la barra de menú y en la Touch Bar de tu Mac. En cuanto
detecta que el CLI de Claude Code está en marcha, muestra su estado en tiempo real:
un punto que pulsa cuando Claude está trabajando y se apaga cuando está en reposo.
Desde la Touch Bar puedes responder a los prompts de Claude sin tocar el teclado:
pulsa «Accept» para confirmar, «Deny» para rechazar, o «Type...» para escribir
cualquier texto que se enviará directamente al terminal.

**Qué necesitas.**

- macOS 13 (Ventura) o posterior.
- Un Mac con Touch Bar física. En Macs sin Touch Bar la barra de menú sigue funcionando
  con normalidad, pero los controles táctiles no estarán disponibles.
- Claude Code CLI instalado y accesible desde PATH (`claude --version` debe funcionar
  en el terminal).
- Permiso de Accessibility concedido en Ajustes del Sistema > Privacidad y Seguridad >
  Accesibilidad. Touchy lo solicita automáticamente al primer arranque.

**Cómo instalarla.**

1. Descarga `Touchy.app` desde la página de releases.
2. Arrástrala a la carpeta Aplicaciones.
3. Ábrela. macOS pedirá confirmación porque el binario viene de fuera del App Store:
   acepta en Ajustes del Sistema > Privacidad y Seguridad.
4. En el diálogo de Accessibility que aparece a continuación, pulsa «Abrir Ajustes
   del Sistema» y activa Touchy en la lista.
5. Listo. El icono de Touchy aparecerá en la barra de menú y la Touch Bar mostrará
   los controles.

Para que Touchy arranque automáticamente al iniciar sesión, abre el menú desde la
barra de menú y activa «Start at Login».
