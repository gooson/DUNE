#!/usr/bin/env python3
"""Validate the shipped catalog and report dates requiring an annual source check.

Run: python3 scripts/validate-seasonal-missions.py --year 2028
Dates announced by organizers never inherit a prior year's date. Lunar calendar
overrides are exercised by Swift tests; this audit asks maintainers to confirm
Korean dates in the year's KASI calendar before publishing that year's event.
"""
import argparse
import calendar
import datetime as dt
import json
from pathlib import Path
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'DUNE/Resources/SeasonalMissions/SeasonalMissionCatalog.json'
ASSETS = ROOT / 'DUNE/Resources/Assets.xcassets/SeasonalMissionBadges'
METRICS = {'workoutMinutes', 'workoutMeters', 'workoutDays', 'sleepDays', 'mindfulMinutes'}

def fixed_date(rule, year):
    """Return the published anchor or a reproducible Gregorian rule (not lunar approximation)."""
    confirmed = rule['confirmedDates'].get(str(year))
    if confirmed:
        return dt.date.fromisoformat(confirmed)
    if rule['kind'] in ('announced', 'lunar'):
        return None
    month = rule['month']
    if rule['kind'] == 'fixed':
        return dt.date(year, month, rule['day'])
    matches = [day for day in range(1, calendar.monthrange(year, month)[1] + 1)
               if (dt.date(year, month, day).weekday() + 1) % 7 + 1 == rule['weekday']]
    ordinal = rule['ordinal']
    return dt.date(year, month, matches[-1 if ordinal == -1 else ordinal - 1])

def validate(entries, assets=ASSETS):
    errors = []
    ids = [e.get('id') for e in entries]
    if len(ids) != len(set(ids)):
        errors.append('Duplicate event IDs')
    activity_source = (ROOT / 'DUNE/Domain/Models/WorkoutActivityType.swift').read_text()
    activities = set(re.findall(r'^    case (\w+)\s*$', activity_source, re.M))
    for e in entries:
        eid = e.get('id', '<missing>')
        try:
            assert re.fullmatch(r'[a-z0-9]+(?:-[a-z0-9]+)*', eid), 'invalid ID'
            assert e['assetName'] == 'SeasonalMission-' + eid, 'asset identity mismatch'
            assert e['regionCode'] is None or re.fullmatch(r'[A-Z]{2}(?:-[A-Z]{3})?', e['regionCode']), 'invalid region'
            assert e['sourceURL'].startswith('https://'), 'missing source URL'
            for field in ('title', 'badgeTitle', 'missionText'):
                assert all(e[field][lang].strip() for lang in ('en','ko','ja')), 'missing translation: '+field
            assert e['goals'], 'empty goals'
            for goal in e['goals']:
                assert goal['metric'] in METRICS, 'invalid metric'
                assert isinstance(goal['target'], (int,float)) and 0 < goal['target'] <= 1_000_000, 'invalid target'
                assert set(goal['activityTypes']) <= activities, 'unknown activity type'
                minimum = goal.get('minimumMinutesPerDay')
                assert minimum is None or 0 < minimum <= 1440, 'invalid per-day threshold'
                if goal['metric'] == 'workoutDays': assert minimum is not None, 'missing day threshold'
            r = e['recurrence']
            assert r['kind'] in ('fixed','weekday','lunar','announced'), 'invalid recurrence'
            assert 1 <= r['durationDays'] <= 366 and -31 <= r['startOffsetDays'] <= 31, 'invalid window'
            assert r['sourceNote'], 'missing rule/source note'
            for year, date in r['confirmedDates'].items():
                assert dt.date.fromisoformat(date).year == int(year) >= 2027, 'invalid confirmed date'
            anchor = fixed_date(r, 2027)
            assert anchor is not None, 'missing seed date'
            if r['kind'] == 'announced':
                assert r['confirmedDates'], 'no published organizer dates'
            if r['kind'] == 'lunar':
                assert 1 <= r['month'] <= 12 and 1 <= r['day'] <= 30, 'invalid lunar rule'
            asset = assets / (e['assetName']+'.imageset')
            contents = json.loads((asset/'Contents.json').read_text())
            image = asset / contents['images'][0]['filename']
            data = image.read_bytes()
            assert data[:8] == b'\x89PNG\r\n\x1a\n', 'invalid PNG'
            assert struct.unpack('>II',data[16:24]) == (512,512), 'wrong app image size'
            assert data[25] in (4,6), 'missing alpha channel'
        except (AssertionError, KeyError, ValueError, TypeError, IndexError, OSError) as ex:
            errors.append(f'{eid}: {ex}')
    return errors

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--year', type=int, default=dt.date.today().year+1)
    parser.add_argument('--approved-seed', action='store_true', help='Assert the initial 13 world / 59 regional seed count')
    args = parser.parse_args()
    if not 2027 <= args.year <= 9998:
        parser.error('year must be 2027...9998')
    entries = json.loads(CATALOG.read_text())
    errors = validate(entries)
    if args.approved_seed and (len(entries) != 72 or sum(e['regionCode'] is None for e in entries) != 13):
        errors.append('Initial approved catalog must contain 13 world + 59 regional definitions')
    if errors:
        print('\n'.join(errors),file=sys.stderr)
        return 1
    world = sum(e['regionCode'] is None for e in entries)
    print(f'PASS: {len(entries)} unique definitions; {world} world / {len(entries)-world} regional; translations, goals, dates and RGBA 512px artwork')
    for e in entries:
        r=e['recurrence']
        date=fixed_date(r,args.year)
        if r['kind']=='announced' and date is None:
            print(f'UNPUBLISHED {args.year} {e["id"]}: organizer confirmation needed; add confirmedDates override. {e["sourceURL"]}')
        elif r['kind']=='lunar' and str(args.year) not in r['confirmedDates']:
            print(f'ANNUAL SOURCE CHECK {args.year} {e["id"]}: KASI confirmation required before publication; add confirmedDates override. https://astro.kasi.re.kr/kor/life/post/calendarData?year={args.year}')
    return 0

if __name__=='__main__':
    raise SystemExit(main())
