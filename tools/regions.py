"""Validate curated encounter slots against the pinned PokéAPI CSVs. No network at runtime."""
import csv
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGIONS = ['관동', '성도', '호연', '신오']
# Per slot: (national number, source location ID). Order defines rarity tiers 4/4/2.
# Each zone covers the named landmark and routes in its wider district.
ZONES = [
    # 관동
    ('1번도로', False, [], [
        (16, 88), (19, 88), (21, 102), (161, 88),
        (163, 88), (60, 154), (84, 102), (77, 102), (311, 88), (312, 88),
    ]),
    ('상록숲', False, [], [
        (10, 155), (13, 155), (16, 155), (165, 155),
        (11, 155), (14, 155), (167, 155), (204, 99), (25, 155), (12, 155),
    ]),
    ('달맞이산', False, [], [
        (41, 80), (74, 80), (27, 80), (46, 80),
        (39, 109), (23, 109), (48, 103), (63, 103), (35, 80), (359, 80),
    ]),
    ('돌산터널', False, [], [
        (66, 87), (50, 73), (74, 87), (81, 90),
        (95, 87), (104, 87), (56, 134), (100, 89), (115, 87), (143, 90),
    ]),
    ('갈색시티', True, [], [
        (72, 151), (52, 130), (54, 131), (129, 151),
        (88, 67), (69, 130), (37, 132), (58, 132), (90, 151), (213, 151),
    ]),
    ('연분홍시티', False, [], [
        (114, 76), (187, 92), (21, 95), (30, 92),
        (198, 95), (33, 92), (211, 91), (218, 95), (113, 92), (369, 91),
    ]),
    ('쌍둥이섬', True, [144], [
        (98, 98), (86, 136), (120, 98), (72, 98),
        (116, 136), (170, 100), (222, 98), (87, 136), (366, 98), (124, 136),
    ]),
    ('챔피언로드', False, [145, 146], [
        (75, 152), (95, 152), (111, 152), (84, 105),
        (28, 105), (102, 105), (85, 105), (217, 152), (232, 152), (370, 106),
    ]),
    ('블루시티동굴', False, [150], [
        (42, 147), (47, 147), (67, 147), (132, 147),
        (64, 147), (82, 147), (101, 147), (130, 147), (202, 147), (215, 107),
    ]),
    # 성도
    ('29번도로', False, [], [
        (161, 108), (163, 84), (16, 108), (19, 108),
        (165, 84), (167, 84), (60, 110), (21, 127), (190, 127), (214, 127),
    ]),
    ('너도밤나무숲', False, [], [
        (10, 78), (43, 78), (46, 78), (41, 78),
        (79, 137), (204, 78), (102, 114), (96, 114), (325, 78), (280, 114),
    ]),
    ('연결동굴', False, [], [
        (41, 112), (74, 135), (179, 112), (194, 112),
        (69, 112), (95, 141), (177, 135), (201, 135), (206, 72), (131, 141),
    ]),
    ('자연공원', False, [], [
        (313, 83), (314, 83), (48, 83), (191, 83),
        (29, 115), (32, 115), (193, 115), (234, 116), (123, 83), (127, 83),
    ]),
    ('소용돌이섬', True, [], [
        (72, 156), (98, 156), (116, 156), (86, 156),
        (81, 118), (209, 118), (128, 118), (241, 118), (83, 118), (213, 70),
    ]),
    ('불탄탑', False, [], [
        (19, 66), (109, 66), (92, 139), (41, 66),
        (66, 81), (61, 75), (180, 123), (126, 66), (327, 66), (441, 66),
    ]),
    ('분노의호수', True, [243, 244, 245], [
        (129, 79), (100, 237), (48, 79), (108, 125),
        (203, 124), (207, 126), (223, 125), (231, 126), (147, 74), (130, 79),
    ]),
    ('사파리존', False, [249], [
        (283, 814), (111, 814), (54, 814), (104, 814),
        (228, 814), (235, 814), (335, 814), (115, 814), (374, 814), (447, 814),
    ]),
    ('은빛산', False, [250], [
        (42, 82), (55, 82), (77, 82), (216, 82),
        (200, 82), (215, 82), (217, 82), (232, 82), (246, 82), (247, 82),
    ]),
    # 호연
    ('101번도로', False, [], [
        (261, 449), (263, 449), (265, 449), (270, 450),
        (273, 450), (278, 451), (183, 450), (341, 450), (280, 450), (320, 451),
    ]),
    ('등화숲', False, [], [
        (265, 438), (276, 438), (285, 438), (261, 438),
        (266, 438), (268, 438), (290, 464), (293, 436), (287, 438), (300, 464),
    ]),
    ('바위동굴', True, [], [
        (41, 437), (74, 437), (296, 437), (304, 437),
        (278, 453), (72, 453), (299, 437), (320, 453), (63, 437), (302, 437),
    ]),
    ('불꽃샛길', False, [], [
        (322, 440), (218, 440), (27, 459), (328, 459),
        (324, 440), (331, 459), (336, 462), (316, 458), (343, 459), (227, 461),
    ]),
    ('119번도로', True, [], [
        (263, 467), (318, 467), (278, 467), (43, 467),
        (309, 466), (339, 468), (352, 467), (357, 467), (349, 467), (359, 468),
    ]),
    ('유성의폭포', False, [], [
        (41, 435), (338, 435), (339, 435), (118, 435),
        (42, 435), (333, 463), (234, 483), (228, 483), (132, 488), (371, 435),
    ]),
    ('송화산', False, [377, 378, 379], [
        (353, 441), (355, 441), (278, 441), (37, 441),
        (262, 469), (44, 469), (319, 470), (358, 441), (235, 489), (185, 813),
    ]),
    ('여울의동굴', True, [380, 381, 382], [
        (363, 445), (361, 445), (41, 445), (72, 445),
        (320, 445), (170, 472), (222, 476), (366, 472), (369, 472), (370, 476),
    ]),
    ('하늘기둥', False, [383, 384], [
        (42, 448), (302, 448), (344, 448), (354, 448),
        (334, 448), (297, 444), (305, 444), (321, 477), (360, 478), (303, 444),
    ]),
    # 신오
    ('201번도로', False, [], [
        (396, 31), (399, 31), (401, 31), (403, 32),
        (406, 34), (74, 15), (54, 33), (63, 33), (29, 31), (32, 31),
    ]),
    ('영원의숲', False, [], [
        (265, 8), (427, 8), (406, 8), (412, 8),
        (415, 8), (420, 8), (417, 7), (418, 7), (425, 7), (479, 25),
    ]),
    ('대습초원', True, [], [
        (194, 11), (193, 11), (453, 11), (451, 11),
        (434, 45), (114, 11), (455, 11), (115, 11), (316, 11), (357, 11),
    ]),
    ('천관산', False, [], [
        (74, 10), (41, 10), (307, 10), (436, 10),
        (173, 10), (299, 10), (433, 10), (236, 42), (443, 20), (359, 10),
    ]),
    ('강철섬', True, [], [
        (72, 1), (422, 1), (456, 1), (81, 9),
        (95, 24), (304, 9), (303, 24), (431, 49), (208, 24), (446, 9),
    ]),
    ('자랑의 뒷마당', False, [], [
        (172, 23), (174, 23), (438, 23), (439, 23),
        (440, 23), (449, 22), (133, 23), (298, 23), (351, 23), (442, 39),
    ]),
    ('217번도로', False, [480, 481, 482, 486], [
        (459, 48), (220, 48), (215, 48), (361, 48),
        (225, 48), (216, 28), (307, 47), (221, 48), (217, 48), (238, 19),
    ]),
    ('귀혼동굴', True, [487, 488], [
        (92, 18), (355, 18), (93, 18), (436, 18),
        (358, 18), (337, 18), (356, 18), (437, 18), (458, 62), (444, 13),
    ]),
    ('하드마운틴', False, [483, 484, 485], [
        (109, 16), (111, 16), (218, 16), (322, 16),
        (227, 16), (324, 16), (323, 16), (219, 16), (374, 56), (175, 64),
    ]),
]
# Two badges unlock the remaining starters, four add fossils and other missing families.
LABS = [
    ([1, 4, 7], [137, 138, 140, 142]),
    ([152, 155, 158], [239, 240]),
    ([252, 255, 258], [345, 347]),
    ([387, 390, 393], [408, 410]),
]


def rows(name):
    with (ROOT / '.cache/dex' / (name + '.csv')).open(encoding='utf-8-sig', newline='') as f:
        yield from csv.DictReader(f)


def sources():
    areas = {int(r['id']): int(r['location_id']) for r in rows('location_areas')}
    methods = {int(r['id']): int(r['encounter_method_id']) for r in rows('encounter_slots')}
    data = defaultdict(set)
    for r in rows('encounters'):
        version = int(r['version_id'])
        if version not in {9, 12, 13, 14, 15, 16}:
            continue
        # Land, rods, surf, rocks, headbutt, fixed encounters, special tiles and trees.
        if methods[int(r['encounter_slot_id'])] not in {1, 2, 3, 4, 5, 6, 7, 20, 21, 25, 26, 27, 30, 31, 55}:
            continue
        data[int(r['pokemon_id']), areas[int(r['location_area_id'])]].add(version)
    return data


def main():
    records = sources()
    loc = {int(r['id']): r for r in rows('locations')}
    names = {int(r['pokemon_species_id']): r['name'] for r in rows('pokemon_species_names')
             if r['local_language_id'] == '3'}
    species = {int(r['id']): r for r in rows('pokemon_species') if int(r['id']) <= 493}
    regular = {n for n, r in species.items() if r['is_mythical'] == r['is_legendary'] == '0'}
    wild = set()
    audit = [['지방', '게임 구역', '배지', '도감 번호', '종', '작품', '원작 장소 ID', '원작 장소', '일반 추첨 기준 비율']]
    titles = {9:'에메랄드', 12:'디아루가', 13:'펄기아', 14:'기라티나', 15:'하트골드', 16:'소울실버'}
    code = ["// Generated by tools/regions.py. Do not edit by hand.", "part of 'game.dart';",
            "", "// dart format off", "const habitats = <List<Habitat>>["]
    guide = ['# 지방별 야생 출현표', '',
             '아래 표에는 미발견 종의 이름도 나온다. [지도 화면](../design/screens/map.png)에서는 발견 전까지 실루엣으로 표시한다.', '',
             '관동·성도는 하트골드와 소울실버, 호연은 에메랄드, 신오는 기라티나(Platinum) 기준이다. 스컹뿡은 디아루가, 나옹마는 펄기아에서 보완했다. 각 구역은 대표 지점과 여러 경로를 묶었다. 시간대, 낚시, 나무, 고정 조우 등 조건을 통합해 10종을 골랐다.', '',
             '각 칸은 종별 기본 비율이다. 전설 후보가 있으면 먼저 합계 0.5%를 배정한다. 남은 일반 추첨에서 같은 종이 해당 구역에 두 번 연속 나오면 다음 추첨 시 그 종의 가중치만 절반으로 낮춰 전체를 다시 계산한다. 비율과 전설 배치는 이 게임의 설정이다.', '',
             '출처는 [PokéAPI CSV](https://github.com/PokeAPI/pokeapi/tree/acf7a9d3a061c6865648e8dc6ce970ae664962fc/data/v2/csv)다. [검증 스크립트](../tools/regions.py)는 도감 번호와 장소 ID를 버전별 기록과 대조한다.']
    def show(ids):
        return ' · '.join(names[i] for i in ids) or '—'

    if len(ZONES) != 36:
        raise ValueError('Expected nine areas per region')
    guide += ['', '[360개 배치의 원작 장소와 버전 대조표](ENCOUNTER_SOURCES.csv)에서 종별로 확인할 수 있다.']
    for index, (name, water, legends, pairs) in enumerate(ZONES):
        region, badge = divmod(index, 9)
        if badge == 0:
            code.append(f'  [ // {REGIONS[region]}')
            guide += ['', '## ' + REGIONS[region], '',
                      '| 배지 | 구역 | 각 15% | 각 7.5% | 각 5% | 전설 후보 |',
                      '| ---: | --- | --- | --- | --- | --- |']
        ids = [i for i, _ in pairs]
        if len(ids) != 10 or len(set(ids)) != 10 or not set(ids) <= regular:
            raise ValueError(name)
        for slot, (n, location) in enumerate(pairs):
            versions = {431: {13}, 434: {12}}.get(n, [{15,16}, {15,16}, {9}, {14}][region])
            if int(loc[location]['region_id']) != region + 1 or not records[n, location] & versions:
                raise ValueError(f'No record for {name} #{n} at {location} in {versions}')
            supported = sorted(records[n, location] & versions)
            audit.append([REGIONS[region], name, badge, n, names[n], ' / '.join(titles[v] for v in supported),
                          location, loc[location]['identifier'], '15%' if slot < 4 else '7.5%' if slot < 8 else '5%'])
        wild.update(ids)
        args = (', water: true' if water else '') + (f', legends: {legends}' if legends else '')
        code.append(f"    Habitat('{name}', {ids}{args}),")
        guide.append(f"| {badge} | {name}{' 💧' if water else ''} | {show(ids[:4])} | {show(ids[4:8])} | {show(ids[8:])} | {show(legends)} |")
        if badge == 8:
            code.append('  ],')
            guide += ['', f'연구소는 배지 2개부터 {show(LABS[region][0])}, 4개부터 {show(LABS[region][1])}까지 포함한다.']
    labs = [i for pair in LABS for group in pair for i in group]
    missing = {n for n in regular - wild if not species[n]['evolves_from_species_id']}
    if set(labs) != missing or len(labs) != len(missing):
        raise ValueError(f'Unexpected research list: {missing}')
    code += ['];', '', 'const researchLists = <({List<int> starters, List<int> extra})>[']
    code += [f'  (starters: {a}, extra: {b}),' for a, b in LABS]
    code += ['];', '// dart format on', '']
    guide += ['', '💧 표시 구역에서는 빈티나의 아름다움이 오른다. 연구소는 이 게임에서 별도로 만든 조우 방식이며 일반 야생 출현표와 분리된다.', '']
    (ROOT / 'lib/region_data.dart').write_text('\n'.join(code), encoding='utf-8')
    (ROOT / 'docs').mkdir(exist_ok=True)
    with (ROOT / 'docs/ENCOUNTER_SOURCES.csv').open('w', newline='', encoding='utf-8-sig') as f:
        csv.writer(f, lineterminator='\n').writerows(audit)
    (ROOT / 'docs/ENCOUNTERS.md').write_text('\n'.join(guide), encoding='utf-8')
    print(f'Verified {len(ZONES)*10} slots, {len(wild)} wild species, {len(labs)} research species')


if __name__ == '__main__':
    main()
