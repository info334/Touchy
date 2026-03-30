# Touchy — Proceso de Release Build

**Versión:** 1.0.0
**Bundle ID:** com.sevefernandez.touchy
**Requisito mínimo:** macOS 13 (Ventura)
**Build system canónico:** Xcode (`TouchClaude.xcodeproj`)

---

## 1. Build de Release desde Xcode

El build de distribución genera el `.app` bundle completo con todos los recursos.
`swift build -c release` produce solo el ejecutable CLI; no sirve para distribución.

### Pasos

1. Abre `TouchClaude.xcodeproj` en Xcode (versión 15.4 o posterior).
2. Selecciona el scheme **Touchy** en la barra superior.
3. Configura el scheme en modo Release:
   - **Product → Scheme → Edit Scheme** (o `Cmd+<`)
   - Panel **Run** → pestaña **Info** → **Build Configuration:** `Release`
   - Cierra el editor de scheme.
4. Selecciona como destino **Any Mac (Apple Silicon, Intel)** o un dispositivo concreto.
5. Ejecuta **Product → Archive** (`Cmd+Shift+B` no es Archive; usa el menú).
   - Xcode compila en Release, empaqueta el `.app` y abre el **Organizer** automáticamente.
6. En el **Organizer**, selecciona el archive recién creado y pulsa **Distribute App**.

---

## 2. Firma con Developer ID

Touchy se distribuye fuera del App Store, por lo que requiere firma con **Developer ID Application**.

### Requisitos previos

- Cuenta activa en el [Apple Developer Program](https://developer.apple.com/programs/) (99 $/año).
- Certificado **Developer ID Application** generado en Xcode o en el portal de Apple.
  - Xcode → **Settings → Accounts → Manage Certificates** → `+` → Developer ID Application.

### En el flujo Distribute App

1. Selecciona **Developer ID** como método de distribución.
2. Marca **Upload to Apple Notarization Service** (activa notarización automática).
3. En **Signing**, elige **Automatically manage signing** o selecciona el certificado manualmente.
4. Revisa el resumen y pulsa **Distribute**.

Xcode firma el binario, lo envía a Apple para notarización y, si el proceso tiene éxito,
descarga el ticket y lo incorpora al `.app` (stapling) antes de entregarte el archivo final.

---

## 3. Notarización

### Opción A — Automática via Xcode (recomendada)

Si seguiste los pasos del apartado anterior con la opción **Upload to Apple Notarization Service**
activada, Xcode gestiona todo: upload, polling del estado y stapling del ticket.
No hay nada más que hacer.

### Opción B — Manual con `xcrun notarytool`

Útil si prefieres notarizar desde CI o desde la línea de comandos sin pasar por el Organizer.

```bash
# 1. Empaquetar el .app en un zip antes de enviarlo
ditto -c -k --sequesterRsrc --keepParent \
    "path/to/Touchy.app" \
    "Touchy-1.0.0.zip"

# 2. Enviar a Apple para notarización
# --apple-id: tu Apple ID de desarrollador
# --team-id:  Team ID que aparece en developer.apple.com/account
# --password: App-Specific Password generada en appleid.apple.com
xcrun notarytool submit "Touchy-1.0.0.zip" \
    --apple-id "tu@email.com" \
    --team-id  "XXXXXXXXXX" \
    --password "xxxx-xxxx-xxxx-xxxx" \
    --wait

# 3. Incorporar el ticket al .app (stapling)
xcrun stapler staple "Touchy.app"

# 4. Verificar el staple
xcrun stapler validate "Touchy.app"
```

> Si usas credenciales en CI, almacénalas en el **Keychain** del agente o como variables
> de entorno protegidas. Nunca en el repositorio.

---

## 4. Verificación post-notarización

Antes de publicar, confirma que macOS Gatekeeper acepta el binario:

```bash
# Comprobación principal: Gatekeeper acepta el bundle
spctl --assess --type exec -vv Touchy.app
# Resultado esperado:
# Touchy.app: accepted
# source=Notarized Developer ID

# Verificar firma del binario
codesign --verify --deep --strict --verbose=2 Touchy.app
# Resultado esperado: Touchy.app: valid on disk

# Comprobar que el ticket de notarización está incorporado (stapled)
xcrun stapler validate Touchy.app
# Resultado esperado: The validate action worked!
```

Si cualquiera de estos comandos falla, no distribuyas. Investiga el error antes de continuar.

---

## 5. Distribución

### Opción A — GitHub Releases (recomendada)

```bash
# Empaquetar el .app en zip para adjuntarlo a la release
ditto -c -k --sequesterRsrc --keepParent \
    "Touchy.app" \
    "Touchy-1.0.0.zip"
```

1. En GitHub, ve a **Releases → Draft a new release**.
2. Crea el tag `v1.0.0` apuntando a `main`.
3. Adjunta `Touchy-1.0.0.zip`.
4. Copia las notas de la release desde `CHANGELOG.md`.
5. Publica.

Los usuarios descargan el zip, extraen `Touchy.app` y lo arrastran a Aplicaciones.
Como el binario está notarizado, macOS lo acepta sin advertencias adicionales.

### Opción B — Homebrew Cask

Útil para usuarios técnicos que prefieren `brew install`.
Requiere publicar primero el zip en GitHub Releases y calcular el SHA-256.

```bash
sha256sum Touchy-1.0.0.zip
```

Crea o actualiza el cask en tu tap privado o en `homebrew/cask` (si aplica):

```ruby
# Formula: touchy.rb
cask "touchy" do
  version "1.0.0"
  sha256 "HASH_SHA256_AQUI"

  url "https://github.com/TU_USUARIO/touchy/releases/download/v#{version}/Touchy-#{version}.zip"
  name "Touchy"
  desc "Menu bar and Touch Bar monitor for Claude Code CLI"
  homepage "https://github.com/TU_USUARIO/touchy"

  app "Touchy.app"
end
```

### Opción C — Distribución directa

Comparte el zip directamente. El requisito es que el `.app` esté firmado y notarizado.

---

## 6. Checklist pre-release

Antes de ejecutar el proceso de release, confirma que todo está en orden:

- [ ] `swift build -c release` pasa sin warnings ni errores
- [ ] `swift run TouchyTests` pasa (todos los tests en verde)
- [ ] `CFBundleShortVersionString` en `Info.plist` refleja la versión a publicar
- [ ] `CFBundleVersion` (build number) incrementado respecto a la release anterior
- [ ] `CHANGELOG.md` actualizado con la sección `[VERSION] - FECHA`
- [ ] `README.md` actualizado si hay cambios en instrucciones de instalación o uso
- [ ] `VERSION` en la raíz del repo actualizado
- [ ] Tag de git creado: `git tag -a v1.0.0 -m "Release 1.0.0"`
- [ ] El archive se ha construido desde la rama `main` (no desde una rama de feature)
- [ ] Verificación Gatekeeper superada: `spctl --assess -vv Touchy.app` → accepted
- [ ] El `.app` notarizado se ha probado en una máquina limpia (sin Xcode instalado)

---

## Referencias

- [Notarizing macOS software before distribution — Apple Developer](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
- [Distributing your app outside the Mac App Store — Apple Developer](https://developer.apple.com/documentation/xcode/distributing-your-app-outside-the-mac-app-store)
- [xcrun notarytool — man page](https://keith.github.io/xcode-man-pages/notarytool.1.html)
- [ADR-001: No App Sandbox](ADR-001-no-app-sandbox.md)
- [ADR-002: Private Touch Bar API](ADR-002-private-touchbar-api.md)
