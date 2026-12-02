# PremiumID RE (Privado)

Repositorio **privado** para descompilar/analizar `PremiumIDPro.apk` y generar artefactos de ingeniería inversa en GitHub Actions.

## Contenido
- `input/PremiumIDPro.apk` - APK original.
- `input/PREMIUM-ID-main.zip` - extensión/fuente ZIP original.
- `.github/workflows/decompile.yml` - workflow de decompilación.
- `output/` - artefactos generados por CI (no se commitea).

## Uso
1. Crea un repositorio **privado** en GitHub.
2. Sube este contenido:
   ```bash
   git init
   git add .
   git commit -m "Initial RE setup"
   git branch -M main
   git remote add origin <TU_REPO_PRIVADO.git>
   git push -u origin main
   ```
3. En GitHub: **Actions > Decompile APK > Run workflow**.
4. Descarga el artifact `decompiled-apk`.

## Notas
- JADX genera Java legible desde DEX y decodifica recursos/manifest.
- El paso de Ghidra intenta análisis headless; para APK/DEX puede ser pesado. Las `.so` nativas se exportan y se pueden analizar con Ghidra por arquitectura.
- Mantén este repo privado: contiene binarios/material sensible.
