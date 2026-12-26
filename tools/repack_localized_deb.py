#!/usr/bin/env python3
from pathlib import Path
import hashlib, io, lzma, shutil, sys, tarfile, tempfile

base, app, launch, store, rexfix, rexplist, template, out = map(Path, sys.argv[1:9])

def read_ar(data):
    assert data[:8] == b'!<arch>\n'
    pos, items = 8, {}
    while pos < len(data):
        h = data[pos:pos+60]; pos += 60
        name = h[:16].decode().strip().rstrip('/')
        size = int(h[48:58].decode().strip())
        items[name] = data[pos:pos+size]
        pos += size + (size & 1)
    return items

def make_ar(items):
    out = bytearray(b'!<arch>\n')
    for name, body in items.items():
        header = f'{name + "/":<16}{0:<12}{0:<6}{0:<6}{0o100644:<8o}{len(body):<10}`\n'.encode()
        if len(header) != 60: raise ValueError('bad ar header')
        out.extend(header); out.extend(body)
        if len(body) & 1: out.extend(b'\n')
    return bytes(out)

def untar_xz(blob, dest):
    with tarfile.open(fileobj=io.BytesIO(blob), mode='r:xz') as tf:
        for m in tf.getmembers():
            if m.name.startswith('/') or '..' in Path(m.name).parts: raise ValueError('unsafe tar path')
        tf.extractall(dest)

def tar_xz(folder):
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode='w', format=tarfile.GNU_FORMAT) as tf:
        tf.add(folder, arcname='./', recursive=False)
        for p in sorted(folder.rglob('*')):
            rel = p.relative_to(folder).as_posix()
            if p.is_dir(): tf.add(p, arcname='./'+rel, recursive=False)
            else: tf.add(p, arcname='./'+rel, recursive=False)
    return lzma.compress(raw.getvalue(), preset=9)

ar = read_ar(base.read_bytes())
arch = None
with tempfile.TemporaryDirectory() as td:
    td=Path(td); root=td/'root'; control=td/'control'; root.mkdir(); control.mkdir()
    untar_xz(ar['data.tar.xz'], root); untar_xz(ar['control.tar.xz'], control)
    postinst=control/'postinst'
    old_comment='# SpringBoard loads EncoreLaunch when it starts: have Sileo offer to restart it.'
    text=postinst.read_text()
    if old_comment not in text: raise SystemExit('expected original postinst comment was not found')
    postinst.write_text(text.replace(old_comment,''))
    ctl=(control/'control').read_text()
    arch=next(x.split(': ',1)[1] for x in ctl.splitlines() if x.startswith('Architecture: '))
    choices=list(root.rglob('Applications/EncoreLite.app/EncoreLite'))
    if len(choices)!=1: raise SystemExit(f'expected one installed app, found {len(choices)}')
    appdst=choices[0].parent
    shutil.rmtree(appdst); shutil.copytree(app, appdst, symlinks=True)
    exe=appdst/'EncoreLite'; exe.chmod(0o755)
    for name, source in (("EncoreLaunch", launch), ("EncoreStore", store)):
        target=root/'Library/MobileSubstrate/DynamicLibraries'/f'{name}.dylib'
        if not target.is_file(): raise SystemExit(f'missing original hook: {target}')
        shutil.copyfile(source, target); target.chmod(0o755)
    rex_target=root/'Library/MobileSubstrate/DynamicLibraries/EncoreRexFix.dylib'
    rex_plist=root/'Library/MobileSubstrate/DynamicLibraries/EncoreRexFix.plist'
    shutil.copyfile(rexfix, rex_target); rex_target.chmod(0o755)
    shutil.copyfile(rexplist, rex_plist); rex_plist.chmod(0o644)
    # Preserve the package identity/scripts; replace only localized source metadata and checksums.
    src=template.read_text().replace('@ARCHITECTURE@',arch)
    src='\n'.join(x for x in src.splitlines() if not x.startswith('Installed-Size:'))+'\n'
    size=sum(p.stat().st_size for p in root.rglob('*') if p.is_file())//1024
    src += f'Installed-Size: {size}\n'
    (control/'control').write_text(src)
    checks=[]
    for p in sorted(root.rglob('*')):
        if p.is_file() and not p.is_symlink():
            checks.append(f'{hashlib.md5(p.read_bytes()).hexdigest()}  {p.relative_to(root).as_posix()}\n')
    (control/'md5sums').write_text(''.join(checks))
    ar['control.tar.xz']=tar_xz(control); ar['data.tar.xz']=tar_xz(root)
    out.parent.mkdir(parents=True,exist_ok=True); out.write_bytes(make_ar(ar))
    # Read-back checks: package identity, architecture and compiled executable must be present.
    check=read_ar(out.read_bytes())
    with tarfile.open(fileobj=io.BytesIO(lzma.decompress(check['control.tar.xz'])),mode='r:') as tf:
        c=tf.extractfile('./control').read().decode()
    assert 'Package: dev.px86.encore-lite' in c and f'Architecture: {arch}' in c and '在 iOS 16 上运行' in c
    with tarfile.open(fileobj=io.BytesIO(lzma.decompress(check['data.tar.xz'])),mode='r:') as tf:
        members=[m.name for m in tf.getmembers()]
        assert any(m.endswith('/Applications/EncoreLite.app/EncoreLite') for m in members)
        assert any(m.endswith('/Library/MobileSubstrate/DynamicLibraries/EncoreLaunch.dylib') for m in members)
        assert any(m.endswith('/Library/MobileSubstrate/DynamicLibraries/EncoreStore.dylib') for m in members)
        assert any(m.endswith('/Library/MobileSubstrate/DynamicLibraries/EncoreRexFix.dylib') for m in members)
        assert any(m.endswith('/Library/MobileSubstrate/DynamicLibraries/EncoreRexFix.plist') for m in members)
print(f'{out} arch={arch} bytes={out.stat().st_size}')
