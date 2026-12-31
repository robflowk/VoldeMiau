"""Build the installable ZIP from the TOC and the add-on's media directories."""
from pathlib import Path
import re
import zipfile

root = Path(__file__).resolve().parents[1]
addon = root / 'VoldeMiau'
toc = (addon / 'VoldeMiau.toc').read_text(encoding='utf-8')
version = re.search(r'^## Version: ([0-9.]+)$', toc, re.M)[1]
icon = re.search(r'^## IconTexture: Interface\\AddOns\\VoldeMiau\\([\w-]+\.tga)$', toc, re.M)[1]
files = ['VoldeMiau.toc', icon]
for line in toc.splitlines():
    name = line.strip()
    if name and not name.startswith('#'):
        if not re.fullmatch(r'[\w-]+\.lua', name):
            raise ValueError(f'Unsupported TOC entry: {name}')
        files.append(name)

for folder, suffix in [('heads', '.tga'), ('sounds', '.ogg')]:
    assets = [f'{folder}/{p.name}' for p in (addon / folder).iterdir()
              if p.suffix == suffix and not p.name.startswith('.') and p.is_file()]
    if not assets:
        raise ValueError(f'No assets in {folder}')
    files.extend(assets)

if len(files) != len(set(files)):
    raise ValueError('Duplicate TOC entry')
sources = {name: addon / name for name in files}
sources['LICENSE.txt'] = root / 'LICENSE'
sources['MEDIA-RIGHTS.txt'] = root / 'MEDIA-RIGHTS.md'
out = root / 'release' / f'VoldeMiau-{version}.zip'
out.parent.mkdir(exist_ok=True)
tmp = out.with_suffix('.zip.tmp')
try:
    with zipfile.ZipFile(tmp, 'w') as archive:
        for name, path in sorted(sources.items()):
            info = zipfile.ZipInfo('VoldeMiau/' + name)
            archive.writestr(info, path.read_bytes(), zipfile.ZIP_DEFLATED)
    with zipfile.ZipFile(tmp) as archive:
        if archive.testzip() is not None or len(archive.namelist()) != len(sources):
            raise ValueError('ZIP verification failed')
    tmp.replace(out)
finally:
    tmp.unlink(missing_ok=True)
print(out, len(sources))
