# language: Python, file: ci/inspect_app.py
# Full teardown of an .ipa on Windows: plist, schemes, entitlements, embedded profile,
# extensions, and a targeted strings scan of the Mach-O.
import io, os, plistlib, re, sys, zipfile, pathlib

path = pathlib.Path(sys.argv[1])
print(f"file  : {path}")
print(f"size  : {path.stat().st_size/1024/1024:.2f} MB")

z = zipfile.ZipFile(path)
names = z.namelist()
print(f"entries: {len(names)}")

apps = [n for n in names if n.startswith('Payload/') and n.count('/') == 2 and n.endswith('/')]
if not apps:
    apps = [n.split('/')[1] for n in names if n.startswith('Payload/')][:1]
print(f"app bundle: {apps}")

plist_name = next((n for n in names if n.startswith('Payload/') and n.endswith('.app/Info.plist')), None)
info = plistlib.loads(z.read(plist_name))
print("\n=== Info.plist ===")
for k in ('CFBundleIdentifier', 'CFBundleDisplayName', 'CFBundleName', 'CFBundleExecutable',
          'CFBundleShortVersionString', 'MinimumOSVersion', 'UIFileSharingEnabled',
          'LSApplicationQueriesSchemes', 'UIBackgroundModes'):
    if k in info:
        print(f"{k:24}: {info[k]}")

print("\n--- CFBundleURLTypes ---")
for t in info.get('CFBundleURLTypes', []):
    print(f"  name={t.get('CFBundleURLName')}  role={t.get('CFBundleTypeRole')}")
    for s in t.get('CFBundleURLSchemes', []):
        print(f"      scheme: {s}")

# nested bundles / extensions
nested = sorted({n.split('/')[2] for n in names
                 if n.startswith('Payload/') and '.app/' in n and n.split('/')[2] not in ('',) and n.count('/') >= 3})
dirs = sorted({n.split('/')[2] for n in names if n.startswith('Payload/') and n.count('/') >= 3})
print(f"\nnested dirs in app: {dirs}")

print("\n--- embedded.mobileprovision ---")
prov = next((n for n in names if n.endswith('embedded.mobileprovision')), None)
if prov:
    raw = z.read(prov)
    i, j = raw.find(b'<?xml'), raw.rfind(b'</plist>') + 8
    try:
        p = plistlib.loads(raw[i:j])
        print('  Name        :', p.get('Name'))
        print('  TeamIDs     :', p.get('TeamIdentifier'))
        print('  Expiration  :', p.get('ExpirationDate'))
        print('  AppIDName   :', p.get('AppIDName'))
        for k, v in sorted(p.get('Entitlements', {}).items()):
            print(f'  ent {k} = {v}')
    except Exception as e:
        print('  parse failed:', e)
else:
    print('  none (unsigned or fakesigned)')

# strings scan of the main binary
exe = info.get('CFBundleExecutable')
cand = [n for n in names if n.startswith('Payload/') and n.endswith(f'.app/{exe}')]
if cand:
    blob = z.read(cand[0])
    print(f"\n--- binary {cand[0]} : {len(blob)/1024/1024:.2f} MB ---")
    needles = [b'wap/pay', b'tenpay', b'applinks', b'associated-domains', b'continueUserActivity',
               b'dl/business', b'weixin://', b'wechat://', b'LSApplicationWorkspace',
               b'openSensitiveURL', b'canOpenURL', b'sourceApplication', b'UniversalLinksOnly',
               b'wxapp', b'mmpayweb', b'__biz', b'subscribe', b'jsapi', b'h5']
    for n in needles:
        cnt = blob.count(n)
        if cnt:
            print(f"  {n.decode():26} x{cnt}")
else:
    print("\nno executable found")
