# ADR-001: No usar App Sandbox

## Estado

Aceptado

## Contexto

Touchy es una aplicacion macOS nativa sin ventana que monitoriza el proceso `claude` y expone controles en la Touch Bar y barra de menu. Para cumplir su funcion, la aplicacion necesita acceso a tres capacidades del sistema que son incompatibles con App Sandbox:

1. **sysctl KERN_PROC_ALL**: lectura de la tabla completa de procesos del sistema para localizar el proceso `claude` por nombre y calcular su uso de CPU. App Sandbox bloquea el acceso a procesos de otros usuarios y limita la visibilidad de la tabla de procesos.

2. **CGEvent.postToPid**: inyeccion de pulsaciones de teclado (Enter para aceptar, Escape para denegar) directamente al proceso terminal que aloja `claude`. Esta API requiere permiso de Accessibility y no funciona dentro de un contenedor sandbox.

3. **Escritura en ~/Library/LaunchAgents**: para la funcionalidad de inicio automatico al login (implementada via LaunchAgentHelper en StatusBarController). App Sandbox restringe el acceso de escritura a este directorio del sistema.

## Decision

Operar sin App Sandbox (`ENABLE_APP_SANDBOX = NO`).

## Consecuencias

- **Hardened Runtime activado** como medida compensatoria de seguridad. Esto garantiza proteccion contra inyeccion de codigo, tampering de librerias y acceso a recursos protegidos del sistema, al tiempo que permite la notarizacion del binario.
- **Distribucion solo fuera de App Store**. La App Store requiere App Sandbox obligatoriamente. Touchy se distribuye como binario notarizado descargable directamente.
- **Permiso de Accessibility requerido**. El usuario debe conceder explicitamente permiso de Accessibility en Ajustes del Sistema > Privacidad y Seguridad. La aplicacion solicita este permiso al arranque mediante `AXIsProcessTrustedWithOptions`.

## Alternativas consideradas

### Entitlement temporal de sandbox

Se evaluo solicitar el entitlement `com.apple.security.temporary-exception.mach-lookup.global-name` para permitir acceso a las APIs requeridas desde dentro del sandbox. Esta opcion fue rechazada porque:

- Los entitlements temporales no cubren `sysctl KERN_PROC_ALL` ni `CGEvent.postToPid`.
- Apple desaconseja los entitlements temporales para aplicaciones nuevas y no los aprueba para App Store.
- La combinacion de APIs requeridas (lectura de procesos + inyeccion de teclas + escritura en LaunchAgents) hace inviable cualquier configuracion parcial de sandbox.
