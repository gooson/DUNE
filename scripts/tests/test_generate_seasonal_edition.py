import datetime as dt
import runpy
import pathlib
import unittest

MODULE = runpy.run_path(str(pathlib.Path(__file__).resolve().parents[1] / "generate-seasonal-edition.py"))


class AnnualSeasonalEditionTests(unittest.TestCase):
    def test_kasi_exact_holiday_window(self):
        page = "<table><tr><td>설날</td><td>1월26일~ 1월28일<br>(수~금)</td><td>추석</td><td>10월 2일~10월 4일</td></tr><tr><td>대체공휴일(설날)</td><td>1월29일</td></tr></table>"
        self.assertEqual(MODULE["korean_holidays"](page, 2028), {
            "kr-newyear": dt.date(2028, 1, 27), "kr-harvest": dt.date(2028, 10, 3)})

    def test_unsupported_holiday_window_remains_pending(self):
        page = "<tr><td>설날</td><td>2월 3일~2월 6일</td></tr>"
        self.assertEqual(MODULE["korean_holidays"](page, 2028), {})

    def test_organizer_year_and_weekday_required(self):
        page = "<p>Date: Friday, March 19, 2027</p>"
        self.assertEqual(MODULE["sleep_day"](page, 2027), dt.date(2027, 3, 19))
        self.assertIsNone(MODULE["sleep_day"](page, 2028))
        self.assertIsNone(MODULE["sleep_day"]("<p>Date: March 21, 2027</p>", 2027))

    def test_stable_different_annual_recipe(self):
        a = MODULE["recipe"]("running-day", 2027)
        b = MODULE["recipe"]("running-day", 2028)
        self.assertEqual(a, MODULE["recipe"]("running-day", 2027))
        for field in ("seed", "frameVariant", "paletteVariant", "surfaceVariant", "compositionVariant"):
            self.assertNotEqual(a[field], b[field])
        events = ["running-day", "kr-newyear", "jp-sports", "bicycle-day", "earth-day"]
        recipes = [MODULE["recipe"](event, 2028) for event in events]
        for field in ("frameVariant", "paletteVariant", "compositionVariant"):
            self.assertGreater(len({recipe[field] for recipe in recipes}), 1)

if __name__ == "__main__":
    unittest.main()
