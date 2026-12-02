#!/usr/bin/env python3
"""Verifica un .ipa antes de pasarlo por Sideloadly.
Uso: python verify_ipa.py ruta\al\archivo.ipa
"""
import sys, zipfile, plistlib, hashlib

if len(sys.argv) != 2:
    print("Uso: python verify_ipa.py archivo.ipa")
    sys.exit(2)

p = sys.argv[1]
problems = []

with open(p, 'rb') as fh:
    data = fh.read()
print("sha256:", hashlib.sha256(data).hexdigest())

z = zipfile.ZipFile(p)
names = z.namelist()

bad_paths = [n for n in names if '\\' in n]
if bad_paths:
    problems.append(f"rutas con backslash en el zip (deberian ser '/'): {bad_paths[:3]}")

apps = sorted({n.split('/')[1] for n in names if n.startswith('Payload/') and n.count('/') >= 2 and n.split('/')[1].endswith('.app')})
if len(apps) != 1:
    problems.append(f"se esperaba exactamente 1 carpeta .app dentro de Payload/, se encontraron: {apps}")

for a in apps:
    prefix = f'Payload/{a}/'
    top_level = sorted({n[len(prefix):].split('/')[0] for n in names if n.startswith(prefix) and n != prefix})
    print("contenido de nivel superior del bundle:", top_level)

    # La causa raiz confirmada del error "Missing bundle ID" / IXErrorDomain Code=13:
    # una carpeta de nivel superior llamada "Resources" (sin distincion de mayusculas)
    # hace que codesign la selle como el "Resources/" de un bundle estilo macOS en vez
    # de con las reglas planas de un .app de iOS, e installd rechaza el bundle.
    bad_dirs = [d for d in top_level if d.lower() == 'resources']
    if bad_dirs:
        problems.append(f"carpeta de nivel superior llamada 'Resources' dentro del bundle: {bad_dirs} <- ESTA es la causa mas probable del 'Missing bundle ID'")

    raw = z.read(prefix + 'Info.plist')
    is_binary = raw[:6] == b'bplist'
    print("formato de Info.plist:", "BINARIO" if is_binary else "XML")
    try:
        raw.decode('ascii')
        print("Info.plist 100% ASCII: si")
    except UnicodeDecodeError as e:
        problems.append(f"Info.plist tiene bytes no-ASCII ({e}); Sideloadly en Windows reescribe este archivo al 'mangle' del bundle ID y puede corromperlo")

    d = plistlib.loads(raw)
    for k in ('CFBundleIdentifier', 'CFBundleExecutable', 'CFBundleName',
              'CFBundleVersion', 'CFBundleShortVersionString', 'MinimumOSVersion'):
        v = d.get(k)
        print(f"{k} = {v!r}")
        if k in ('CFBundleIdentifier', 'CFBundleExecutable') and not v:
            problems.append(f"falta {k} en Info.plist")
        if isinstance(v, str) and '$(' in v:
            problems.append(f"{k} todavia tiene una variable sin resolver: {v!r}")

    exe = d.get('CFBundleExecutable')
    if exe:
        exe_path = prefix + exe
        print("ejecutable presente:", exe_path in names)
        if exe_path not in names:
            problems.append(f"no se encontro el ejecutable declarado ({exe_path}) dentro del IPA")

    cr_path = prefix + '_CodeSignature/CodeResources'
    if cr_path in names:
        cr_raw = z.read(cr_path)
        try:
            cr = plistlib.loads(cr_raw)
            rules_blob = repr(cr.get('rules', {})) + repr(cr.get('rules2', {}))
            if 'Resources/' in rules_blob:
                problems.append("el sellado (_CodeSignature/CodeResources) usa una regla 'Resources/' de envoltorio estilo macOS: este bundle sera rechazado por iOS")
            else:
                print("_CodeSignature presente, reglas de recursos: planas (sin envoltorio Resources/)")
        except Exception as e:
            print(f"_CodeSignature presente pero no se pudo parsear ({e})")
    else:
        print("_CodeSignature: no presente (IPA sin firmar, es normal antes de Sideloadly)")

print()
if problems:
    print(f"=== {len(problems)} PROBLEMA(S) ENCONTRADO(S) ===")
    for pr in problems:
        print(" -", pr)
    sys.exit(1)
else:
    print("=== Sin problemas conocidos detectados ===")
