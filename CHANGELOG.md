# Changelog

All notable changes to Touchy will be documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [1.0.0] - 2026-03-30

### Added

- Monitorización del proceso `claude` CLI vía `sysctl(KERN_PROC_ALL)` y `proc_pidinfo`.
  Sin fork ni exec: la lectura de la tabla de procesos es una llamada directa al kernel,
  sin lanzar procesos hijo.
- Máquina de estados con histéresis para distinguir `idle` de `thinking`:
  requiere dos lecturas consecutivas por encima del umbral de CPU (5 %) antes de
  cambiar de estado, evitando parpadeos por picos puntuales.
- Indicador de estado en Touch Bar: punto circular que permanece gris en reposo
  y pulsa en amarillo mientras Claude está trabajando.
- Barra de progreso indeterminada en Touch Bar, visible únicamente durante el estado
  `thinking`.
- Etiqueta de CPU en Touch Bar con el porcentaje de uso actualizado cada segundo
  (ej. `Claude working... (CPU ~12%)`).
- Botón «Accept» (verde) en Touch Bar: envía la tecla Enter al terminal que aloja
  el proceso `claude`. Solo activo cuando el estado es `thinking`.
- Botón «Deny» (rojo) en Touch Bar: envía Escape al terminal. Solo activo cuando
  el estado es `thinking`.
- Botón «Type...» (azul) en Touch Bar: abre un panel flotante para escribir texto
  libre que se envía carácter a carácter al terminal y finaliza con Enter.
- Icono en la barra de menú (símbolo SF `brain`) con estado en tiempo real del monitor.
- Elemento de menú «Reveal Terminal»: activa y enfoca la ventana del terminal que
  aloja el proceso `claude`. Se desactiva automáticamente cuando no hay proceso activo.
- Elemento de menú «Start at Login»: instala o desinstala un LaunchAgent en
  `~/Library/LaunchAgents/com.touchy.plist` para arranque automático al inicio de sesión.
- Aviso en la barra de menú cuando el permiso de Accessibility está denegado,
  con enlace directo a Ajustes del Sistema > Privacidad y Seguridad.
- Solicitud de permiso de Accessibility al primer arranque mediante
  `AXIsProcessTrustedWithOptions`, con diálogo nativo del sistema.
- Presentación de la Touch Bar en el system tray vía selector privado
  `presentSystemModalTouchBar:systemTrayItemIdentifier:`, con guard de disponibilidad
  en tiempo de ejecución (ver ADR-002).
- Arquitectura modular en dos capas: `TouchyCore` (lógica pura sin dependencias AppKit,
  testeable de forma aislada) y capa `App` (AppKit, UI, monitor de proceso).
- Suite de tests ejecutable sin Xcode instalado mediante `swift run TouchyTests`
  (ver nota en README sobre la limitación de `swift test`).

### Security

- Hardened Runtime activado como medida compensatoria al operar sin App Sandbox
  (ver ADR-001). Protege contra inyección de código, tampering de librerías y acceso
  no autorizado a recursos del sistema, y permite la notarización del binario.
- Eliminación del fallback de inyección de pulsaciones al bus HID global del sistema.
  Los keystrokes se dirigen exclusivamente al PID del terminal que aloja `claude`
  mediante `CGEvent.postToPid`. Si no se resuelve el terminal, la acción se descarta.
- Cola serial `com.touchy.sendText` para el envío de texto carácter a carácter.
  Elimina la condición de carrera que podía reordenar caracteres en envíos rápidos.
- Generación del plist de LaunchAgent con `PropertyListSerialization.data(fromPropertyList:)`
  en lugar de construcción manual de XML. Elimina la posibilidad de inyección XML
  si la ruta del ejecutable contiene caracteres especiales.
- Comprobación explícita de `AXIsProcessTrusted()` al arranque. Cuando el permiso
  está denegado, la app muestra un aviso en el menú en lugar de fallar silenciosamente.
