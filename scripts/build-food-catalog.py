#!/usr/bin/env python3
"""Build DUNE's offline food packs from data.go.kr standard JSON and USDA FDC.

Run with a private scratch directory containing the original releases, e.g.
python3 scripts/build-food-catalog.py /private/tmp/dune-nutrition-research
Pass --fetch in a fresh directory to retrieve public sources. The portal's
standard JSON export currently limits processed food to 50,000 items.
"""
import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import re
import urllib.parse
import urllib.request
from zipfile import ZipFile
import zlib

OUTPUT = Path(__file__).resolve().parents[1] / 'DUNE/Data/Resources'
PORTAL = 'https://www.data.go.kr'
FDC = 'https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_foundation_food_json_2026-10-29.zip'
BRANDS = 'https://api.nal.usda.gov/fdc/v1/foods/search?api_key=DEMO_KEY&query=kimchi&dataType=Branded&pageSize=200'
# Field names include the output unit. Prefer the published kcal field, then
# Atwater specific before general. No nutrient is derived from a missing one.
NUTRIENTS = {
    'energyKcal': ('ENERC', (1008, 2048, 2047), 'kcal'),
    'carbohydratesG': ('CHOCDF', (1005,), 'g'),
    'proteinG': ('PROT', (1003,), 'g'),
    'fatG': ('FATCE', (1004,), 'g'),
    'fiberG': ('FIBTG', (1079,), 'g'),
    'sugarG': ('SUGAR', (2000, 1063), 'g'),
    'sodiumMG': ('NAT', (1093,), 'mg'),
    'saturatedFatG': ('FASAT', (1258,), 'g'),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def get(path, url, fetch, hashes):
    if fetch and not path.exists():
        with urllib.request.urlopen(url, timeout=90) as response:
            path.write_bytes(response.read())
    data = path.read_bytes()
    hashes[path.name] = sha(data)
    return data


def number(value):
    if value in ('', None):
        return None
    n = float(value)
    if not math.isfinite(n):
        raise ValueError(value)
    return n if n >= 0 else None


def portion(raw, unit):
    # Never infer density or select just one component of a mixed meal.
    match = re.fullmatch(r'(\d+(?:\.\d+)?)\s*' + unit, raw or '', re.I)
    value = float(match[1]) if match else 0
    return value if 0 < value <= 100_000 else None


def korea(pk, root, fetch, hashes):
    # Follow the portal's standard download manager. Preserve JSON precision,
    # UTF-8 names and nulls without a lossy EUC-KR CSV conversion.
    header = json.loads(get(root / f'{pk}.header.json',
                            f'{PORTAL}/download/columList.json?pk={pk}&ext=JSON', fetch, hashes))
    columns = {c['columCode']: c['columNm'] for c in header['columList']}
    for key, _, unit in NUTRIENTS.values():
        if not columns[key].lower().endswith(f'({unit})'):
            raise ValueError(f'Unexpected column: {columns[key]}')
    rows = []
    count = int(header['totalCount'])
    for page in range(1, math.ceil(count / 10000) + 1):
        query = urllib.parse.urlencode(dict(publicDataPk=pk, colNmList=header['tableVO']['colNmList'],
                                           totalCount=count, svcTableNm=header['tableVO']['svcTableNm'],
                                           perPage=10000, page=page), doseq=True)
        rows.extend(json.loads(get(root / f'{pk}.{page}.json',
                                   f'{PORTAL}/download/standard.json?{query}', fetch, hashes)))
    if not rows or len(rows) != count:
        raise ValueError(f'Incomplete export for {pk}')
    codes = Counter(r['FOOD_CD'] for r in rows)
    for r in rows:
        unit = {'100g': 'g', '100ml': 'ml'}[r['NUT_CON_SRTR_QUA']]
        code = r['FOOD_CD']
        name = r['FOOD_NM']
        # NIFS reuses two codes for different cuts of tuna and shrimp preparations.
        suffix = '-' + sha(name.encode())[:12] if codes[code] > 1 else ''
        brand = r.get('REST_NM') or r.get('MFR_NM')
        nutrients = {}
        for field, (key, _, _) in NUTRIENTS.items():
            n = number(r[key])
            # Quarantine impossible concentrations instead of turning them into zeros.
            if n is not None and unit == 'g' and (
                    (field.endswith('G') and field != 'sodiumMG' and n > 100)
                    or (field == 'energyKcal' and n > 1000)):
                n = None
            if n is not None:
                nutrients[field] = n
        yield dict(id=f"{pk}:{code}{suffix}:{r['CRTR_YMD']}", sourceID=code,
                   name=name.replace('_', ' '), brand=brand if brand != '해당없음' else None,
                   source=r['SRC_NM'], release=r['CRTR_YMD'], preparation=r['FOOD_ORIGIN_NM'],
                   method=r['DATA_PROD_NM'], reportNumber=r.get('ITEM_MNFTR_RPT_NO'),
                   basisAmount=100, basisUnit='grams' if unit == 'g' else 'milliliters',
                   rawServing=r.get('SERV_SIZE') or None, rawWeight=r.get('FOOD_SIZE') or None,
                   servingAmount=portion(r.get('SERV_SIZE'), unit),
                   packageAmount=portion(r.get('FOOD_SIZE'), unit), nutrients=nutrients)


def valid_gtin(code):
    return bool(re.fullmatch(r'[0-9]{8}|[0-9]{12,14}', code)) and sum(
        int(d) * (1 if i % 2 == 0 else 3) for i, d in enumerate(reversed(code))) % 10 == 0


def us(root, fetch, hashes):
    path = root / 'foundation-2026-10.zip'
    get(path, FDC, fetch, hashes)
    with ZipFile(path) as archive:
        foundation = json.loads(archive.read(archive.namelist()[0]))['FoundationFoods']
    branded = json.loads(get(root / 'us-kimchi.json', BRANDS, fetch, hashes))['foods']
    for row in foundation + branded:
        product = row['dataType'] == 'Branded'
        gtin = row.get('gtinUpc')
        # USDA GBFPD publishes values per 100 of the supplier's unit. Never
        # convert a volume to weight or infer a unit for an unknown label.
        basis = 'grams'
        if product:
            unit_code = (row.get('servingSizeUnit') or '').strip().upper()
            basis = {'G': 'grams', 'GRM': 'grams', 'ML': 'milliliters', 'MLT': 'milliliters'}.get(unit_code)
            if not basis or not valid_gtin(gtin or ''):
                continue
        raw = {n['nutrientId'] if product else n['nutrient']['id']: n for n in row['foodNutrients']}
        nutrients = {}
        energy_id = None
        for field, (_, ids, unit) in NUTRIENTS.items():
            for key in ids:
                if key not in raw:
                    continue
                item = raw[key]
                if (item if product else item['nutrient'])['unitName'].lower() != unit:
                    raise ValueError(f'Unexpected FDC unit for {key}')
                n = number(item.get('value' if product else 'amount'))
                if n is not None:
                    nutrients[field] = n
                    if field == 'energyKcal':
                        energy_id = key
                    break
        code = str(row['fdcId'])
        release = row['publishedDate'] if product else '2026-10-29'
        yield dict(id=f'USDA:{code}:{release}', sourceID=code, name=row['description'],
                   source='USDA FoodData Central', brand=row.get('brandOwner'), release=release,
                   preparation=row['dataType'], method=f'FDC {energy_id}' if energy_id else None,
                   basisAmount=100, basisUnit=basis, nutrients=nutrients, gtin=gtin,
                   servingAmount=number(row.get('servingSize')) or None)


def write(name, rows, hashes, sources, license_name):
    rows = list(rows)
    if len({r['id'] for r in rows}) != len(rows) or any(not r['name'].strip() for r in rows):
        raise ValueError(f'Invalid identifiers or names in {name}')
    data = b''.join(json.dumps({k: v for k, v in r.items() if v is not None},
                               ensure_ascii=False, separators=(',', ':'), sort_keys=True).encode() + b'\n'
                    for r in sorted(rows, key=lambda r: r['id']))
    pack = zlib.compress(data, 9)
    (OUTPUT / f'{name}.bin').write_bytes(pack)
    print(name, len(rows), 'rows,', sum(bool(r.get("gtin")) for r in rows), 'GTINs,', len(pack), 'bytes')
    return dict(version=1, count=len(rows), sha256=sha(pack), size=len(data),
                sources=sources, license=license_name, originalSHA256=hashes)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--fetch', action='store_true')
    args = parser.parse_args()
    args.directory.mkdir(parents=True, exist_ok=True)
    manifest = {}
    for name, ids in [('food-kr', [15100070, 15100065]), ('food-products', [15100066])]:
        hashes = {}
        rows = (row for pk in ids for row in korea(pk, args.directory, args.fetch, hashes))
        manifest[name] = write(name, rows, hashes, [f'{PORTAL}/data/{pk}/standard.do' for pk in ids],
                               '공공데이터포털 이용허락범위 제한 없음')
    hashes = {}
    manifest['food-us'] = write('food-us', us(args.directory, args.fetch, hashes), hashes,
                                [FDC, BRANDS.replace('api_key=DEMO_KEY&', '')], 'USDA FoodData Central CC0 1.0')
    (OUTPUT / 'food-manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n',
                                              encoding='utf-8')


if __name__ == '__main__':
    main()
