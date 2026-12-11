"""Encode generated recipe illustrations as WebP without cropping or resizing."""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'build/recipe-image-tools'))
from PIL import Image

state = json.loads((ROOT / 'build/recipe-image-job-state.json').read_text(encoding='utf-8'))
output = ROOT / 'assets/images/recipes'
output.mkdir(parents=True, exist_ok=True)
manifest = []
for job in sorted(state['completed'],key=lambda item:item['id']):
    target = output / ('editorial-20261207-'+job['id']+'.webp')
    original = Path(job['path'])
    if not target.exists():
        with Image.open(original) as image:
            image.convert('RGB').save(target,'WEBP',quality=88,method=6)
    with Image.open(target) as image:
        image.verify()
    manifest.append(dict(id=job['id'],dish=job.get('dish','Rote-Linsen-Suppe'),
        prompt=job['prompt'],asset=target.relative_to(ROOT).as_posix(),
        sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
        public_url='https://xeujowhyrwymrgjvfjhz.supabase.co/storage/v1/object/public/km-recipe-images/'+target.name))
    # Only remove the byte-identical temporary copies made by this task.
    intermediate = output / (job['id']+'.png')
    if intermediate.exists() and intermediate.resolve().is_relative_to(output.resolve()):
        if hashlib.sha256(intermediate.read_bytes()).digest()==hashlib.sha256(original.read_bytes()).digest():
            intermediate.unlink()
(ROOT / 'supabase/data/recipe_image_prompts_20261207.json').write_text(
    json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(f'{len(manifest)} verified WebP recipe images, {sum((ROOT/i["asset"]).stat().st_size for i in manifest)/1024/1024:.2f} MiB in total.')
