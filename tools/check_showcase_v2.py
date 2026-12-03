"""Check the preserved first showcase and the complete revised render package."""
from zipfile import ZipFile
from PIL import Image
from check_final_showcase import root, expected

folder = root/'assets/previews/final_3d_showcase_v2'
required = expected | {'Before_After_Comparison.png'}
assert {p.name for p in folder.glob('*.png')} == required
index = (folder/'INDEX.md').read_text()
with ZipFile(folder/'Dustfall_Final_3D_Showcase.zip') as archive:
    assert set(archive.namelist()) == required | {'INDEX.md'}
    assert archive.testzip() is None
    for name in required:
        path = folder/name
        with Image.open(path) as image:
            assert image.size == (1920, 1080), name
            image.verify()
        assert f'./{name}' in index, name
        assert archive.read(name) == path.read_bytes(), name
print('PASS: 65 revised PNGs, linked index, and byte-matching ZIP; first showcase preserved')
