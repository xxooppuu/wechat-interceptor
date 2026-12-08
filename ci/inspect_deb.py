# language: Python, file: ci/inspect_deb.py
# Minimal ar + tar reader so a .deb can be verified on Windows without dpkg.
import gzip, io, lzma, pathlib, sys, tarfile

base = pathlib.Path(sys.argv[1])
for p in sorted(base.glob('*.deb')):
    print('=' * 58)
    print(p.name, p.stat().st_size, 'bytes')
    raw = p.read_bytes()
    if raw[:8] != b'!<arch>\n':
        print('  not an ar archive'); continue
    off, members = 8, {}
    while off + 60 <= len(raw):
        hdr = raw[off:off + 60]
        name = hdr[:16].decode().strip().rstrip('/')
        size = int(hdr[48:58].decode().strip())
        members[name] = raw[off + 60:off + 60 + size]
        off += 60 + size + (size % 2)
    print('  members:', list(members))

    def unpack(blob):
        try:
            return lzma.decompress(blob)          # .xz and legacy .lzma
        except Exception:
            pass
        if blob[:2] == b'\x1f\x8b':
            return gzip.decompress(blob)
        return blob

    for m in ('control.tar.xz', 'control.tar.gz', 'control.tar.lzma', 'control.tar'):
        if m in members:
            t = tarfile.open(fileobj=io.BytesIO(unpack(members[m])))
            for n in t.getnames():
                if n.strip('./').split('/')[-1] in ('control', 'postinst', 'prerm', 'postrm'):
                    txt = t.extractfile(n).read().decode('utf-8', 'replace')
                    print(f'  --- {n.strip("./")} ---')
                    for line in txt.strip().splitlines():
                        print('   ', line)
            break

    for m in ('data.tar.xz', 'data.tar.gz', 'data.tar.lzma', 'data.tar'):
        if m in members:
            t = tarfile.open(fileobj=io.BytesIO(unpack(members[m])))
            print('  --- payload ---')
            for n in t.getnames():
                if n.strip('./'):
                    print('   ', n.strip('./'))
            for n in t.getnames():
                if n.endswith('.dylib'):
                    f = t.extractfile(n).read()
                    print('    dylib bytes:', len(f), 'magic:', f[:8].hex())
            break

