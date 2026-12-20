#!/usr/bin/env python3
"""Produce the next annual DUNE mission inventory and published-date candidate catalog.

The app computes recurring occurrences and edition artwork itself, even offline.
This maintenance tool discovers organizer-published dates and emits reviewable
catalog data for the next app release without altering the source checkout.
"""
import argparse
import datetime as dt
import html.parser
import json
import pathlib
import re
import runpy
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
CATALOG = ROOT / "DUNE/Resources/SeasonalMissions/SeasonalMissionCatalog.json"
FIXED_DATE = runpy.run_path(str(ROOT / "scripts/validate-seasonal-missions.py"))["fixed_date"]
SLEEP_URL = "https://worldsleepday.org/press"
KASI_URL = "https://astro.kasi.re.kr/kor/life/post/calendarData?year={year}"


class PageReader(html.parser.HTMLParser):
    """Extract table cells and readable text without external dependencies."""

    def __init__(self):
        super().__init__()
        self.rows = []
        self.text = []
        self.row = None
        self.cell = None

    def handle_starttag(self, tag, attrs):
        if tag == "tr":
            self.row = []
        elif self.row is not None and tag in ("td", "th"):
            self.cell = []

    def handle_data(self, data):
        self.text.append(data)
        if self.cell is not None:
            self.cell.append(data)

    def handle_endtag(self, tag):
        if tag in ("td", "th") and self.cell is not None and self.row is not None:
            self.row.append(" ".join(self.cell).strip())
            self.cell = None
        elif tag == "tr" and self.row is not None:
            self.rows.append(self.row)
            self.row = None


def korean_holidays(page, year):
    reader = PageReader()
    reader.feed(page)
    matches = {}
    labels = {"설날": "kr-newyear", "추석": "kr-harvest"}
    pattern = re.compile(r"(\d{1,2})\s*월\s*(\d{1,2})\s*일\s*[~～–-]\s*(\d{1,2})\s*월\s*(\d{1,2})\s*일")
    for row in reader.rows:
        for index, cell in enumerate(row[:-1]):
            event = labels.get(cell.strip())
            if not event:
                continue
            match = pattern.search(row[index + 1])
            if match is None:
                continue
            try:
                month1, day1, month2, day2 = map(int, match.groups())
                first = dt.date(year, month1, day1)
                last = dt.date(year, month2, day2)
            except ValueError:
                continue
            if last - first != dt.timedelta(days=2):
                continue
            anchor = first + dt.timedelta(days=1)
            if event in matches and matches[event] != anchor:
                raise ValueError("Conflicting KASI holiday rows")
            matches[event] = anchor
    return matches


def sleep_day(page, year):
    reader = PageReader()
    reader.feed(page)
    text = " ".join(reader.text)
    pattern = re.compile(r"Date\s*:\s*(?:Friday\s*,?\s*)?March\s+(\d{1,2})\s*,\s*" + str(year) + r"\b", re.I)
    dates = [dt.date(year, 3, int(day)) for day in pattern.findall(text) if 10 <= int(day) <= 21]
    dates = set(date for date in dates if date.weekday() == 4)
    return dates.pop() if len(dates) == 1 else None


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "DUNE-annual-mission-catalog/1.0"})
    with urllib.request.urlopen(request, timeout=15) as response:
        data = response.read(2_000_001)
        if len(data) > 2_000_000:
            raise ValueError("Published calendar page exceeds expected size")
        return data.decode(response.headers.get_content_charset() or "utf-8", errors="replace")


def stable_hash(value):
    seed = 14_695_981_039_346_656_037
    for item in value.encode():
        seed = ((seed ^ item) * 1_099_511_628_211) & ((1 << 64) - 1)
    return seed


def recipe(event_id, year):
    seed = stable_hash(f"dune-seasonal-v1:{event_id}:{year}")
    identity = stable_hash(f"dune-seasonal-event-v1:{event_id}")
    edition = year - 2027
    return {"version": 1, "seed": str(seed), "frameVariant": (identity % 6 + edition) % 6,
            "paletteVariant": ((identity >> 8) % 7 + edition) % 7,
            "surfaceVariant": ((identity >> 16) % 4 + edition) % 4,
            "compositionVariant": ((identity >> 24) % 5 + edition) % 5}


def inventory(catalog, year):
    records = []
    for entry in catalog:
        rule = entry["recurrence"]
        anchor = FIXED_DATE(rule, year)
        start = anchor + dt.timedelta(days=rule.get("startOffsetDays", 0)) if anchor else None
        end = start + dt.timedelta(days=rule.get("durationDays", 1)) if start else None
        records.append({"eventID": entry["id"], "occurrenceID": f'{entry["id"]}:{year}', "year": year,
                        "regionCode": entry.get("regionCode"), "title": entry["title"],
                        "start": str(start) if start else None,
                        "endExclusive": str(end) if end else None,
                        "published": start is not None, "sourceURL": entry["sourceURL"],
                        "goals": entry["goals"], "artwork": recipe(entry["id"], year)})
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--year", type=int, default=max(2027, dt.date.today().year + 1))
    parser.add_argument("--output-dir", type=pathlib.Path, required=True)
    parser.add_argument("--fetch-published-dates", action="store_true")
    args = parser.parse_args()
    if not 2027 <= args.year <= 9998:
        parser.error("year must be between 2027 and 9998")
    catalog = json.loads(CATALOG.read_text())
    discoveries = {}
    if args.fetch_published_dates:
        for url, parse in ((KASI_URL.format(year=args.year), lambda page: korean_holidays(page, args.year)),
                           (SLEEP_URL, lambda page: {"sleep-day": sleep_day(page, args.year)})):
            try:
                candidates = parse(fetch(url))
                for key, value in candidates.items():
                    if value:
                        discoveries[key] = {"date": str(value), "source": url}
            except (OSError, ValueError) as error:
                print(f"Source check unavailable: {url} ({error})")
    candidate = json.loads(json.dumps(catalog))
    for entry in candidate:
        found = discoveries.get(entry["id"])
        if found:
            # Never replace a previously confirmed edition automatically.
            entry["recurrence"].setdefault("confirmedDates", {}).setdefault(str(args.year), found["date"])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    records = inventory(candidate, args.year)
    pending = [record["eventID"] for record in records if not record["published"]]
    for name, value in (("catalog-candidate.json", candidate), ("annual-edition.json", records),
                        ("source-evidence.json", discoveries)):
        (args.output_dir / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    print(f"{args.year}: {len(records)-len(pending)} dated missions; {len(pending)} awaiting confirmation; "
          f"{len(records)} distinct edition recipes")
    for event in pending:
        print(f"UNPUBLISHED: {event}")


if __name__ == "__main__":
    main()
