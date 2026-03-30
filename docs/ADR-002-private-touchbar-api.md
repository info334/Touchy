# ADR-002: Uso de API privada para presentar Touch Bar en system tray

## Estado

Aceptado

## Contexto

No existe API publica de AppKit para presentar una NSTouchBar en el system tray sin activar la ventana principal de la aplicacion. Touchy es una aplicacion sin ventana (LSUIElement) que necesita mostrar controles persistentes en la Touch Bar para interactuar con el proceso Claude.

La unica alternativa conocida para conseguir este comportamiento es el selector privado `presentSystemModalTouchBar:systemTrayItemIdentifier:`, disponible como metodo de clase en NSTouchBar.

## Decision

Usar el selector privado con un guard de disponibilidad en tiempo de ejecucion:

1. Se verifica con `responds(to:)` que la clase NSTouchBar reconoce el selector antes de invocarlo.
2. Si el selector no existe (por ejemplo, en una futura version de macOS que lo elimine), se registra un error via `os.Logger` con categoria `touchbar` y se retorna sin invocar nada.
3. La invocacion se realiza mediante `unsafeBitCast` para obtener un puntero de funcion con la firma correcta `(@convention(c) (AnyObject, Selector, NSTouchBar, NSTouchBarItem.Identifier) -> Void)`.

## Consecuencias

- **Positivas:** La Touch Bar aparece como item persistente en el system tray, sin necesidad de que la app tenga una ventana activa. Esto proporciona la UX deseada de controles siempre accesibles.
- **Negativas:** El selector puede dejar de existir en futuras versiones de macOS. En ese caso, la Touch Bar simplemente no aparecera y el usuario vera un mensaje de error en Console.app. La funcionalidad del menu de la barra de estado no se ve afectada.
- **Incompatibilidad con App Store:** El uso de API privada impide la distribucion via App Store (ya descartada en ADR-001 por otras razones).

## Versiones verificadas

- macOS 13 (Ventura)
- macOS 14 (Sonoma)
- macOS 15 (Sequoia)

## Alternativas consideradas

### No presentar en system tray

Presentar la Touch Bar solo cuando la aplicacion esta activa. Rechazada porque Touchy es una app LSUIElement sin ventana; el usuario nunca la "activa" de forma convencional, lo que haria que la Touch Bar no apareciera nunca.

### SwiftUI App lifecycle

Migrar a SwiftUI App con WindowGroup o MenuBarExtra para obtener una Touch Bar gestionada por el sistema. Rechazada porque:

- Requiere romper compatibilidad con el ciclo de vida actual basado en NSApplication.
- MenuBarExtra no ofrece control sobre la presentacion en system tray de la Touch Bar.
- No resuelve el problema fundamental: AppKit no expone API publica para system tray Touch Bar.

### DFRFoundation framework

Usar el framework privado DFRFoundation directamente. Rechazada porque anade una dependencia adicional a un framework privado sin beneficio sobre el selector unico que ya usamos, y complica el linkado.
