from pathlib import Path
import re, zipfile
root = Path(__file__).resolve().parents[1]
addon = root / 'VoldeMiau'
toc = (addon / 'VoldeMiau.toc').read_text()
version = re.search(r'^## Version: ([0-9.]+)$', toc, re.M)[1]
files = ['VoldeMiau.toc'] + re.findall(r'^[A-Za-z]+\.lua$', toc, re.M)
files += [f'sounds/voldork_{n}_{v}.ogg' for n in range(1,7) for v in (25,50,75,100)]
files += [f'heads/voldork_{n}.tga' for n in range(1,6)]
out = root / 'release' / f'VoldeMiau-{version}.zip'
out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out, 'w') as z:
    for name in sorted(files):
        z.writestr(zipfile.ZipInfo('VoldeMiau/' + name), (addon / name).read_bytes(), zipfile.ZIP_DEFLATED)
with zipfile.ZipFile(out) as z:
    assert z.testzip() is None and len(z.namelist()) == len(set(files))
print(out, len(files))
