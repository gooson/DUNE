import copy
import importlib.util
import json
from pathlib import Path
import unittest

MODULE = Path(__file__).resolve().parents[1] / 'validate-seasonal-missions.py'
spec = importlib.util.spec_from_file_location('seasonal_validator', MODULE)
validator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)

class SeasonalMissionValidationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.entries = json.loads(validator.CATALOG.read_text())

    def test_shipped_catalog_and_assets(self):
        self.assertEqual(validator.validate(self.entries), [])

    def test_duplicate_id_fails(self):
        entries = copy.deepcopy(self.entries)
        entries[1]['id'] = entries[0]['id']
        self.assertIn('Duplicate event IDs', validator.validate(entries))

    def test_invalid_sensor_target_and_missing_translation_fail(self):
        for bad in (0, -1, float('nan'), float('inf')):
            entry = copy.deepcopy(self.entries[0])
            entry['goals'][0]['target'] = bad
            self.assertTrue(validator.validate([entry]))
        entry = copy.deepcopy(self.entries[0])
        entry['title']['ja'] = ''
        self.assertTrue(validator.validate([entry]))

    def test_mission_window_fits_bounded_evidence_and_receipt_grace(self):
        entry = copy.deepcopy(self.entries[0])
        entry['recurrence']['durationDays'] = 39
        self.assertTrue(validator.validate([entry]))

    def test_announced_dates_are_not_extrapolated(self):
        entry = next(e for e in self.entries if e['id']=='sleep-day')
        self.assertEqual(str(validator.fixed_date(entry['recurrence'],2027)), '2027-03-19')
        self.assertIsNone(validator.fixed_date(entry['recurrence'],2028))

    def test_future_weekday_rules(self):
        expected = {'running-day':'2028-06-07','walking-day':'2028-10-01','jp-marine':'2028-07-17','jp-sports':'2028-10-09','us-memorial':'2028-05-29','us-thanksgiving':'2028-11-23'}
        for entry in self.entries:
            if entry['id'] in expected:
                self.assertEqual(str(validator.fixed_date(entry['recurrence'],2028)),expected[entry['id']])

if __name__=='__main__':
    unittest.main()
