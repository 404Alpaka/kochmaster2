"""Encode generated recipe assets as WebP, without resizing or changing composition."""
import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'build/recipe-image-tools'))
from PIL import Image

jobs = []
for name in ['zutio-image-jobs.json', 'zutio-dessert-image-jobs.json']:
    jobs.extend(json.loads((ROOT / 'build' / name).read_text(encoding='utf-8-sig'))['completed'])
assert len(jobs) == len({j['id'] for j in jobs}), 'Duplicate generated job ID'
if '--allow-partial' not in sys.argv:
    assert len(jobs) == 120, f'Only {len(jobs)} of 120 images generated'
output = ROOT / 'assets/images/recipes'
output.mkdir(parents=True, exist_ok=True)
upload = ROOT / 'build/zutio-recipe-upload-final-20261207'
upload.mkdir(parents=True, exist_ok=True)
manifest = []
for job in sorted(jobs, key=lambda j: j['id']):
    source = Path(job['path'])
    target = output / ('editorial-20261207-' + job['id'] + job.get('asset_suffix', '') + '.webp')
    if not target.exists():
        with Image.open(source) as picture:
            picture.convert('RGB').save(target, 'WEBP', quality=84, method=5)
    with Image.open(target) as picture:
        width, height = picture.size
        picture.verify()
    shutil.copy2(target, upload / target.name)
    manifest.append(dict(id=job['id'], dish=job['dish'], prompt=job['prompt'],
        asset=target.relative_to(ROOT).as_posix(), original_generated_path=str(source),
        width=width, height=height, sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
        public_url='https://xeujowhyrwymrgjvfjhz.supabase.co/storage/v1/object/public/km-recipe-images/' + target.name))
(ROOT / 'supabase/data/zutio_recipe_image_prompts_20261207.json').write_text(
    json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(f'{len(manifest)} generated WebP recipe assets verified.')
