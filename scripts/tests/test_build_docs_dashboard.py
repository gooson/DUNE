"""Structural contracts for generated documentation and source-backed shortcuts."""
from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('dashboard_builder', ROOT / 'scripts/build-docs-dashboard.py')
BUILDER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BUILDER)


class Page(HTMLParser):
    def __init__(self, source):
        super().__init__()
        self.tables = []
        self.table = None
        self.row = None
        self.cell = None
        self.script = None
        self.documents = ''
        self.in_palette = False
        self.palette_text = []
        self.feed(source)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'table':
            self.table = []
        elif tag == 'tr' and self.table is not None:
            self.row = []
        elif tag in ('td', 'th') and self.row is not None:
            self.cell = []
        elif tag == 'br' and self.cell is not None:
            self.cell.append('\n')
        elif tag == 'script':
            self.script = attrs.get('id')
        elif tag == 'dialog' and attrs.get('id') == 'command-palette':
            self.in_palette = True

    def handle_data(self, data):
        if self.cell is not None:
            self.cell.append(data)
        if self.script == 'document-data':
            self.documents += data
        if self.in_palette:
            self.palette_text.append(data)

    def handle_endtag(self, tag):
        if tag in ('td', 'th') and self.cell is not None:
            self.row.append(''.join(self.cell).strip())
            self.cell = None
        elif tag == 'tr' and self.row is not None:
            self.table.append(self.row)
            self.row = None
        elif tag == 'table' and self.table is not None:
            self.tables.append(self.table)
            self.table = None
        elif tag == 'script':
            self.script = None
        elif tag == 'dialog':
            self.in_palette = False


class DashboardBuildTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.page = Page(BUILDER.render())

    def test_shortcut_rows_are_two_cells_and_cover_registered_phrases(self):
        rows = next(table for table in self.page.tables if table[0] == ['동작', '등록 문구'])
        self.assertEqual(len(rows), 11)
        for row in rows:
            self.assertEqual(len(row), 2, row)
        source = (ROOT / 'DUNE/App/Intents/DUNEShortcuts.swift').read_text()
        phrases = re.findall(r'"([^"\n]*\\\(\.applicationName\)[^"\n]*)"', source)
        self.assertTrue(phrases)
        documented = '\n'.join(row[1] for row in rows[1:])
        for phrase in phrases:
            with self.subTest(phrase=phrase):
                self.assertIn(phrase.replace(r'\(.applicationName)', '{앱 이름}'), documented)

    def test_palette_count_matches_complete_unique_html_inventory(self):
        documents = json.loads(self.page.documents)
        paths = {document['path'] for document in documents}
        self.assertEqual(len(paths), len(documents))
        self.assertEqual(paths, {item['path'] for item in BUILDER.inventory()})
        self.assertIn(f'문서 {len(paths)}개', ''.join(self.page.palette_text))


class DashboardInventoryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.dashboard = self.root / 'docs/dashboard'
        self.dashboard.mkdir(parents=True)
        for name in ('design-system.json', 'reader-content.css', 'template.html.in'):
            shutil.copyfile(ROOT / 'docs/dashboard' / name, self.dashboard / name)
        self.write('docs/design/theme-map/manifest.json', '{"themes": []}')
        self.write('docs/public.html', '<title>Public</title>')
        self.write('docs/index.html', '<title>Nested index</title>')
        paths = patch.multiple(
            BUILDER, ROOT=self.root, OUTPUT=self.root / 'index.html',
            TEMPLATE=self.dashboard / 'template.html.in',
            SYSTEM=self.dashboard / 'design-system.json',
        )
        paths.start()
        self.addCleanup(paths.stop)

    def write(self, relative, contents):
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding='utf-8')

    def test_inventory_prunes_excluded_directories(self):
        self.write('index.html', '<title>Dashboard</title>')
        self.write('docs/.hidden.html', '<title>Hidden</title>')
        self.write('.worktrees/other/docs/private.html', '<title>Other checkout</title>')
        self.write('docs/node_modules/dependency/doc.html', '<title>Dependency</title>')
        (self.root / 'docs/alias').symlink_to(self.root / 'docs', target_is_directory=True)

        # Run the audit hook in a child process because hooks cannot be removed.
        code = '''
import json
from pathlib import Path
import runpy
import sys

builder = runpy.run_path(sys.argv[1])
root = Path(sys.argv[2])
inventory = builder['inventory']
inventory.__globals__.update(ROOT=root, OUTPUT=root / 'index.html')
visited = []
sys.addaudithook(lambda event, args: visited.append(args[0]) if event == 'os.scandir' else None)
print(json.dumps({'entries': inventory(), 'visited': visited}))
'''
        result = subprocess.run(
            [sys.executable, '-B', '-c', code, BUILDER.__file__, str(self.root)],
            check=True, capture_output=True, text=True,
        )
        evidence = json.loads(result.stdout)
        self.assertEqual(
            {item['path'] for item in evidence['entries']}, {'docs/index.html', 'docs/public.html'},
        )
        visited = {
            part for path in evidence['visited'] for part in Path(path).relative_to(self.root).parts
        }
        self.assertIn('docs', visited)
        self.assertTrue(visited.isdisjoint({'.worktrees', 'node_modules', 'alias'}), visited)

    def test_check_reports_all_stale_outputs_without_writing_them(self):
        with patch('sys.argv', ['build-docs-dashboard.py']), redirect_stdout(io.StringIO()):
            BUILDER.main()
        (self.dashboard / 'design-system.css').unlink()
        self.write('index.html', 'old index')
        unchanged_scene = self.dashboard / 'dune-scene-light.svg'
        original_scene = unchanged_scene.read_bytes()

        diagnostic = io.StringIO()
        with patch('sys.argv', ['build-docs-dashboard.py', '--check']), redirect_stderr(diagnostic):
            with self.assertRaises(SystemExit) as failure:
                BUILDER.main()

        self.assertEqual(failure.exception.code, 1)
        message = diagnostic.getvalue()
        self.assertIn('index.html', message)
        self.assertIn('docs/dashboard/design-system.css', message)
        self.assertNotIn('dune-scene-', message)
        self.assertIn('python3 scripts/build-docs-dashboard.py', message)
        self.assertFalse((self.dashboard / 'design-system.css').exists())
        self.assertEqual((self.root / 'index.html').read_text(), 'old index')
        self.assertEqual(unchanged_scene.read_bytes(), original_scene)

    def test_inventory_reuses_target_lookup_only_within_one_scan(self):
        self.write('docs/first.html', '''
            <meta http-equiv="refresh" content="0; url=public.html?redirect">
            <a href="public.html#top">Public</a>
            <a href="missing.html">Missing</a>
            <a href="missing.html?preview">Preview</a>
        ''')
        self.write('docs/second.html', '<a href="%70ublic.html">Public</a>')
        self.write('other/third.html', '<a href="public.html">Different target</a>')
        public = self.root / 'docs/public.html'
        missing = self.root / 'docs/missing.html'
        resolved = []
        original_resolve = Path.resolve

        def count_resolution(path, *args, **kwargs):
            resolved.append(path)
            return original_resolve(path, *args, **kwargs)

        with patch.object(Path, 'resolve', count_resolution):
            entries = {entry['path']: entry for entry in BUILDER.inventory()}

        self.assertEqual(entries['docs/first.html']['links'], ['docs/public.html'])
        self.assertEqual(entries['docs/first.html']['redirect'], 'docs/public.html')
        self.assertEqual(entries['docs/second.html']['links'], ['docs/public.html'])
        self.assertEqual(entries['other/third.html']['links'], [])
        self.assertEqual(resolved.count(public), 1)
        self.assertEqual(resolved.count(missing), 1)

        public.unlink()
        self.write('docs/missing.html', '<title>Available</title>')
        entries = {entry['path']: entry for entry in BUILDER.inventory()}
        self.assertEqual(entries['docs/first.html']['links'], ['docs/missing.html'])
        self.assertEqual(entries['docs/first.html']['redirect'], '')

    def test_build_and_check_collect_inventory_once_per_invocation(self):
        for args in ([], ['--check']):
            with self.subTest(args=args):
                output = io.StringIO()
                with patch('sys.argv', ['build-docs-dashboard.py', *args]), redirect_stdout(output):
                    with patch.object(BUILDER, 'inventory', wraps=BUILDER.inventory) as inventory:
                        BUILDER.main()
                        inventory.assert_called_once_with()
                self.assertIn('2 HTML documents', output.getvalue())


if __name__ == '__main__':
    unittest.main()
