"""Bundle the supplied Game Pixel Archive ZIP and cached PokéAPI metadata."""
import csv
import json
from pathlib import Path
import re
import sys
import unicodedata
import zipfile

root = Path(__file__).resolve().parents[1]
ids = range(1, 494)
sprites = {n: {} for n in ids}

with zipfile.ZipFile(sys.argv[1]) as archive:
    for entry in archive.infolist():
        name = unicodedata.normalize("NFC", entry.filename)
        match = re.fullmatch(r"([1-4])세대/기본/([0-9]+)(x[1-5]?|y|z)?s\.png", name)
        if not match:
            continue
        n, suffix = int(match[2]), match[3] or ""
        if n not in ids or int(match[1]) != 1 + sum(n > end for end in [151,251,386]):
            raise ValueError(name)
        if suffix in sprites[n] or entry.file_size > 1024 * 1024:
            raise ValueError(name)
        data = archive.read(entry)
        if not data.startswith(b'\x89PNG\r\n\x1a\n'):
            raise ValueError(name)
        sprites[n][suffix] = data

def table(name):
    with (root / '.cache/dex' / (name + '.csv')).open(encoding='utf-8-sig', newline='') as f:
        yield from csv.DictReader(f)

names = {int(r['pokemon_species_id']):r['name'] for r in table('pokemon_species_names') if r['local_language_id']=='3'}
species = {int(r['id']): r for r in table('pokemon_species')}
types = {r['type_id']:r['name'] for r in table('type_names') if r['local_language_id']=='3'}
type_list = {i:[] for i in ids}
for row in table('pokemon_types'):
    i=int(row['pokemon_id'])
    if i in ids: type_list[i].append(types[row['type_id']])

# Only unambiguous, level-only evolution is enabled in the current battle prototype.
evolution = {}
for row in table('pokemon_evolution'):
    target=int(row['evolved_species_id'])
    if target not in ids or row['evolution_trigger_id']!='1' or not row['minimum_level'] or row['is_default']!='1':
        continue
    if any(row[k] not in ('','0') for k in list(row)[7:]):
        continue
    source=int(species[target]['evolves_from_species_id'])
    if source in ids: evolution.setdefault(source,set()).add((target,int(row['minimum_level'])))

def display_size(n):
    if n == 143:
        return 90
    # Follow the reference's treatment of the Pikachu line (Pichu is a baby).
    depth = 0
    parent = species[n]['evolves_from_species_id']
    while parent and int(parent) in ids and species[int(parent)]['is_baby'] != '1':
        depth += 1
        parent = species[int(parent)]['evolves_from_species_id']
    return (56, 67, 90)[min(depth, 2)]

lines=['// Generated from the supplied ZIP and PokéAPI tables by tools/catalog.py.',
       '// Index zero is reserved. Keep IDs aligned with the existing local save.',
       'typedef Species = ({String name, String types, int rank, double size, int? next, int level});',
       'const catalog = <Species>[',"(name:'',types:'',rank:0,size:56,next:null,level:0),"]
forms = {}
files = {}
for n in ids:
    keys = sorted(sprites[n])
    if not keys or (keys[0] != '' and n not in [412,413]) or not names[n] or not type_list[n]:
        raise ValueError(f'Missing species {n}')
    if len(keys)>1: forms[n]=keys
    for suffix in keys:
        files[f'{n:03d}{suffix}.png'] = sprites[n][suffix]
    rank = 2 if species[n]['is_mythical']=='1' else int(species[n]['is_legendary'])
    evos=evolution.get(n,set())
    nxt,level=next(iter(evos)) if len(evos)==1 else ('null',0)
    lines.append(f"(name:'{names[n]}',types:'{' · '.join(type_list[n])}',rank:{rank},size:{display_size(n)},next:{nxt},level:{level}),")
lines.append('];\nconst formSuffixes = <int,List<String>>{')
lines.extend(f'{n}:{json.dumps(keys)},' for n,keys in forms.items())
lines.append('};\n')
if len(files)!=579: raise ValueError('Unexpected form count')
out = root / 'assets/partners'
out.mkdir(parents=True, exist_ok=True)
for name, data in files.items():
    (out / name).write_bytes(data)
(root/'lib/catalog.dart').write_text('\n'.join(lines), encoding='utf-8')
print(len(files),'PNGs,', len(forms),'species with forms,',len(evolution),'level evolutions')
