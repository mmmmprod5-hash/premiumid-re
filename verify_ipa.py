import sys, zipfile, plistlib, hashlib
p = sys.argv[1]
print("sha256:", hashlib.sha256(open(p,'rb').read()).hexdigest())
z = zipfile.ZipFile(p)
apps = {n.split('/')[1] for n in z.namelist() if n.startswith('Payload/') and n.count('/')>=2}
print("apps:", apps)
for a in apps:
    raw = z.read(f'Payload/{a}/Info.plist')
    print("formato:", "BINARIO" if raw[:6]==b'bplist' else "XML")
    d = plistlib.loads(raw)
    for k in ('CFBundleIdentifier','CFBundleExecutable','CFBundleName','CFBundleVersion','CFBundleShortVersionString','MinimumOSVersion'):
        print(k, '=', repr(d.get(k)))
    print("ejecutable existe:", f"Payload/{a}/{d['CFBundleExecutable']}" in z.namelist())
    print("_CodeSignature:", any('_CodeSignature' in n for n in z.namelist()))
