"""Generate the 493-species evolution graph from the same PokéAPI snapshot as stats.py."""
import csv
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def table(name):
    with (ROOT / '.cache/dex' / (name + '.csv')).open(encoding='utf-8-sig', newline='') as f:
        yield from csv.DictReader(f)


def korean(table_name, key):
    return {int(r[key]): r['name'] for r in table(table_name) if r['local_language_id'] == '3'}


species = {int(r['id']): r for r in table('pokemon_species') if int(r['id']) <= 493}
items = korean('item_names', 'item_id')
moves = korean('move_names', 'move_id')
# Keep pre-Gen V routes even when a newer rule is the API default.
routes = {}
for r in table('pokemon_evolution'):
    target = int(r['evolved_species_id'])
    if target not in species or int(r['version_group_id']) > 10:
        continue
    if int(r['evolved_pokemon_form_id'] or 0) > 493:
        continue
    if target in routes:
        raise ValueError(f'Duplicate route to {target}')
    routes[target] = r

expected = {i for i, s in species.items() if s['evolves_from_species_id']}
if set(routes) != expected or len(expected) != 246:
    raise ValueError('Incomplete evolution graph')

levels = {}
for r in table('pokemon_moves'):
    if r['version_group_id'] == '9' and r['pokemon_move_method_id'] == '1':  # Platinum
        key = (int(r['pokemon_id']), int(r['move_id']))
        levels[key] = min(levels.get(key, 101), int(r['level']))

# Reserve -1 for the game's single-player cable. Positive keys are PokéAPI item IDs.
inventory = {-1: ('통신케이블', 375)}
graph = defaultdict(list)
for target, r in sorted(routes.items()):
    source = int(species[target]['evolves_from_species_id'])
    if target == 292:  # optional bonus when Nincada evolves into Ninjask
        if source != 290 or r['evolution_trigger_id'] != '4':
            raise ValueError('Unexpected Shedinja rule')
        continue
    args = [str(target)]
    if r['minimum_level']:
        args.append("level: " + r['minimum_level'])
    if r['minimum_happiness']:
        args.append('friendship: 220')
    if r['minimum_beauty']:
        args.append('beauty: ' + r['minimum_beauty'])
    if r['party_species_id']:
        args.append("companion: " + r['party_species_id'])
    if r['relative_physical_stats']:
        args.append("comparison: " + r['relative_physical_stats'])
    if r['gender_id']:
        args.append("female: " + {'1': 'true', '2': 'false'}[r['gender_id']])
    if r['location_id']:
        # Moss Rock, Ice Rock and magnetic field in the game's Sinnoh map.
        args.append('area: ' + {'8':'1', '48':'6', '10':'3'}[r['location_id']])
    if r['known_move_id']:
        move = int(r['known_move_id'])
        args.append(f"move: '{moves[move]}', learnAt: {levels[source, move]}")
    if r['percentage_chance']:
        args.append('silcoon: ' + {266:'true', 268:'false'}[target])
    item = int(r['trigger_item_id'] or r['held_item_id'] or 0)
    if r['evolution_trigger_id'] == '2':
        args.append('trade: true')
        item = item or -1
    if item:
        if item > 0:
            inventory[item] = (items[item], 250 if r['trigger_item_id'] or item == 110 else 375)
        args.append(f'item: {item}')
    if len(args) == 1:
        raise ValueError(f'No rule for {target}')
    graph[source].append('Evolution(' + ', '.join(args) + ')')

out = ['// Generated from PokéAPI by tools/evolutions.py. Do not edit by hand.',
       "part of 'game.dart';", '', '// dart format off',
       'const evolutionItems = <int, ({String name, int price})>{']
for item, (name, price) in sorted(inventory.items()):
    out.append(f"  {item}: (name: '{name}', price: {price}),")
out.extend(['};', '', 'const evolutions = <int, List<Evolution>>{'])
for source, rules in sorted(graph.items()):
    out.append(f"  {source}: [{', '.join(rules)}],")
out.extend(['};', '', '// Female probability in eighths for species with sex-specific routes.',
            'const _femaleRates = <int, int>{'])
for source in sorted(graph):
    if any('female:' in rule for rule in graph[source]):
        out.append(f"  {source}: {species[source]['gender_rate']},")
out.extend(['};', '// dart format on', ''])
(ROOT / 'lib/evolution_data.dart').write_text('\n'.join(out), encoding='utf-8')
print(len(graph), 'sources,', len(routes), 'targets,', len(inventory), 'items')
