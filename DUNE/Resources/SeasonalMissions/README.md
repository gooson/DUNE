# Annual mission catalog

`SeasonalMissionCatalog.json` is the production source of truth. It begins in 2027;
2026 comparison artwork is never shipped. `localization-keys.json` is a maintenance
export for merging the English keys and Korean/Japanese translations into the shared
String Catalog. Runtime strings use that catalog, not a language switch.

Fixed Gregorian dates, nth/last weekdays, and confirmed lunar dates generate a fresh occurrence
ID (`event-id:year`) each year. The event uses the user's time zone and an exclusive
end boundary. A seven-calendar-day receipt window follows the event; only exercise
inside the event contributes. An earned snapshot stays immutable after that window.

World Sleep Day is organizer-announced. Its 2027 March 19 date was verified at
https://worldsleepday.org/press . Later years remain unpublished until maintainers
add that year's `confirmedDates` entry after checking the organizer. No extrapolation.

Korean lunar days need annual comparison with the KASI calendar:
https://astro.kasi.re.kr/kor/life/post/calendarData?year=2027 . The 2027 Seollal anchor
is February 7; the approved CSV's February 6 represents the beginning of the three-day
mission (February 6–8). Chuseok is September 15, with a September 14–16 mission.
`startOffsetDays: -1` and `durationDays: 3` describe both windows. Substitute public
holidays do not extend these event windows. Future Korean lunar dates require KASI-confirmed annual overrides before publication.
A Foundation calendar probe showed that `.chinese` reports 2027-02-06 as lunar 1/1
even with a Seoul timezone, whereas the Korean date is February 7. Therefore the app
does not extrapolate Chinese lunar dates for Korean events. The annual validator
prints the KASI confirmation requirement; unconfirmed lunar occurrences stay unpublished.

Japanese weekday rules follow the Cabinet Office:
https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html . National events refer to the
actual anniversary, not substitute public holidays. DUNE's parks event uses the
approved August 21–25 window independently of Apple's annually announced challenge.
The sleep mission spans March 18–20 around the confirmed 2027 event; New Year is
January 1–31 and Songkran April 13–15. Other entries are one local calendar day.

2027 assets are 512px RGBA derivatives of the approved original design sources in
`docs/design/layout-map/assets/seasonal-missions/`. Each asset is named exactly
`SeasonalMission-<id>` without a folder namespace prefix. Later editions preserve the
country/event motif and event-specific frame, palette, surface and composition offsets that advance each edition in
`SeasonalMissionArtwork`. Never change an existing recipe version: add a new version
and keep prior award versions renderable. Seeds do not use randomized Swift hashing.

Annual maintenance:

1. Run `python3 scripts/validate-seasonal-missions.py --year YEAR`. Use `--approved-seed`
   only to assert the initial 13 world / 59 regional seed, not when extending the catalog.
2. Check organizer dates and Korean lunar exceptions; add confirmed date overrides.
3. Merge new localized keys into the shared String Catalog and run its formatter.
4. Run the validator's Python tests and the two SeasonalMission Swift test suites.
5. Compare new edition artwork and all changed event windows before release.

The monthly `Seasonal Mission Calendar` GitHub Actions workflow checks the current
and next editions and uploads the dated inventory, artwork recipes, organizer source
evidence and a candidate catalog. For a manual check:

```sh
python3 scripts/generate-seasonal-edition.py --year 2028 --fetch-published-dates --output-dir /tmp/dune-seasonal-2028
```

In the live 2028 candidate check on December 20, 2026, KASI returned January 27
(Seollal) and October 3 (Chuseok) as provisional anchors. World Sleep Day had no
2028 organizer announcement. Review publication status before transferring these
candidate dates into the bundled production catalog. The scheduled workflow has
read-only repository access and never publishes provisional dates automatically.
The 69 recurring events and their distinct edition artwork generate automatically
on-device, including offline operation; date confirmation is required for the three
externally announced or Korean lunar events. Issued artwork assets and recipe
versions remain bundled, and awarded receipts retain their issued definitions.

The current evidence contract supports mission windows of up to 38 calendar days plus seven late-receipt days. The 45-day local and HealthKit lookback covers the entire allowed window. Fixed and offset dates can cross a year boundary. Keep distinct sequential workouts even when their starts are less than two minutes apart. The Watch prioritizes a fresh, currently actionable workout mission over grace-period records and displays it as the first home card.
