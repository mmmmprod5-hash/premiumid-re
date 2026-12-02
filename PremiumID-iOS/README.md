# Premium ID iOS

Port iOS del proyecto **Premium ID** (extensi?n MV3 v15.1 / APK `com.premium.id.pro` v8.2), creado como proyecto Xcode en una carpeta nueva.

## Fuentes analizadas
- ZIP fuente funcional: `PREMIUM-ID-main.zip` (`manifest.json`, `background.js`, `content.js`, `popup.js`, `bypass-core.js`, etc.).
- APK: `PremiumIDPro.apk` (manifest, `classes.dex`, assets JS, `vpn.dat`, libs nativas `libwg*.so`, `libguard.so`).
- Decompilado JADX adjunto: `decompiled-apk/jadx/...` (`MainActivity.java`, `Guard.java`, manifiesto, clases WireGuard).
- REA Android: `inspect_android_package` no disponible localmente por falta de `REA_JADX_MCP_JAR`; Ghidra no ejecutado localmente (solo fuente/zip en Downloads). El repo `premiumid-re` incluye workflow CI para JADX/Ghidra best-effort.

## Qu? incluye este port
- `PremiumIDiOS.xcodeproj` + app Swift/UIKit con `WKWebView`.
- UI adaptada de la extensi?n (`Web/popup_ios.html`, `popup.css`, iconos).
- Puente nativo JS?Swift para:
  - lectura de portapapeles (`premium_id:...`),
  - restauraci?n V4 (cookies),
  - restauraci?n V5 HBO Max (limpieza previa de cookies HBO/Max + set cookies completas),
  - restauraci?n V6 (inyecci?n `localStorage/sessionStorage` en WKWebView y recarga),
  - generaci?n de tokens Netflix v?a endpoint iOS UI (port de `background.js`/`MainActivity.m28s`).
- `SessionInjectViewController`: abre la plataforma destino e inyecta storage V6.
- Workflow GitHub Actions macOS para build sin firma: `.github/workflows/ios-build.yml`.

## Paridad funcional (estado)
- **Cubierto**: detecci?n de c?digo en portapapeles, parseo V4/V5/V6, plataformas de la extensi?n, HBO cookie clear + restore V5, HiDive/Disney V6 storage injection, Netflix token generation (phone/desktop/tv) y apertura de URLs.
- **Parcial / no port?til 1:1**: scripts `content.js`/`bypass-core.js` del ZIP est?n incluidos como recursos, pero no se inyectan con el mismo modelo de extensi?n MV3; el comportamiento depende del flujo WKWebView nativo.
- **No portado**: VPN/WireGuard (`libwg*.so`, `com.wireguard.*`, `GoBackend.VpnService`), guardia/descifrado nativo (`libguard.so`), assets APK cifrados (`assets/*.js`, `vpn.dat`), comportamiento Android-espec?fico (intents, VpnService, instalador APK).
- **Disney refresh token**: la extensi?n lo renueva desde pesta?a con BAM API; en iOS se inyecta el storage V6, pero la renovaci?n autom?tica equivalente no est? implementada completamente.

## Limitaciones importantes
- **No se puede generar un IPA firmado instalable en este entorno Windows**. La compilaci?n y firma final requieren **macOS + Xcode + Apple Developer Program** (certificado/provisioning).
- El workflow incluido usa `CODE_SIGNING_ALLOWED=NO`; genera artefacto de build sin firma, **no** un IPA listo para instalar en iPhone real.
- Para IPA instalable desde CI/macOS se necesitan secretos Apple (certificado `.p12`, provisioning profile, API key/App Store Connect o fastlane match). **No incluir secretos en el repo**.

## Compilar en macOS
1. Abre `PremiumIDiOS.xcodeproj` en Xcode 15+.
2. Selecciona tu Team en Signing & Capabilities.
3. Ajusta Bundle Identifier si hace falta (`com.premiumid.ios` por defecto).
4. Ejecuta en simulador o dispositivo real.

## CLI macOS (build sin firma)
```bash
xcodebuild -project PremiumIDiOS.xcodeproj -scheme PremiumIDiOS -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" BUILD_DIR=build build
```

## GitHub Actions
- Workflow: `.github/workflows/ios-build.yml` (macOS runner, `workflow_dispatch`).
- Para exportar IPA firmado, agregar paso de archive/export con `ExportOptions.plist` y secretos de firma Apple en GitHub Actions Secrets.

## Estructura
- `PremiumIDiOS/AppDelegate.swift`, `SceneDelegate.swift` - arranque app.
- `PremiumIDiOS/MainViewController.swift` - WKWebView, puente nativo, restore V4/V5/V6, Netflix tokens.
- `PremiumIDiOS/SessionInjectViewController.swift` - inyecci?n V6 en sitio destino.
- `PremiumIDiOS/Web/` - recursos portados de la extensi?n.
- `PremiumIDiOS/Resources/icons` - iconos.

## Nota legal/t?cnica
Este repo contiene un port t?cnico con fines de an?lisis/interoperabilidad. Respeta t?rminos de servicio de las plataformas y leyes aplicables antes de usar o distribuir.
