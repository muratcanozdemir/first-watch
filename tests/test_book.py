"""The book's includes and links resolve, and every output is shown."""

import contextlib
import io
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "doc"
sys.path.insert(0, str(ROOT / "src"))
PAGES = {p.name: p.read_text() for p in sorted(DOCS.glob("*.md"))}


class BookTest(unittest.TestCase):
    def test_includes_exist_and_are_not_empty(self):
        for name, text in PAGES.items():
            for target in re.findall(r"\{\{#include (.+?)\}\}", text):
                with self.subTest(page=name, include=target):
                    self.assertTrue((DOCS / target).is_file())
                    self.assertTrue((DOCS / target).read_text().strip())

    def test_demos_run(self):
        for name, text in PAGES.items():
            for code in re.findall(r"^```python,demo\n(.*?)^```", text, re.M | re.S):
                with self.subTest(page=name), contextlib.redirect_stdout(io.StringIO()) as out:
                    exec(compile(code, name, "exec"), {})
                    self.assertTrue(out.getvalue().strip())

    def test_every_output_is_in_the_book(self):
        book = "".join(PAGES.values())
        for out in (ROOT / "k8s" / "out").glob("*.txt"):
            with self.subTest(output=out.name):
                self.assertIn(f"{{{{#include ../k8s/out/{out.name}}}}}", book)

    def test_symptom_index_covers_every_chapter(self):
        for name, text in PAGES.items():
            if "\n## Diagnosing\n" in text:
                with self.subTest(page=name):
                    self.assertIn(f"({name}#diagnosing)", PAGES["symptoms.md"])

    def test_every_exercise_is_run(self):
        script = (ROOT / "tools" / "exercises.sh").read_text()
        for name, text in PAGES.items():
            if "\n## Change one thing\n" in text:
                with self.subTest(page=name):
                    self.assertIn(f"\n{name.removesuffix('.md')}() {{\n", script)

    def test_chapter_numbers_match_the_summary(self):
        # Prefix pages are not list items, so mdBook does not number them.
        chapters = re.findall(r"^- \[.+?\]\(([^)]+\.md)\)", PAGES["SUMMARY.md"], re.M)
        for name, text in PAGES.items():
            for number, page in re.findall(r"\[[Cc]hapter\s+(\d+)\]\(([^)#]+\.md)", text):
                with self.subTest(page=name, link=page):
                    self.assertEqual(int(number), chapters.index(page) + 1)

    def test_summary_lists_every_page(self):
        listed = set(re.findall(r"\]\(([^)]+\.md)\)", PAGES["SUMMARY.md"]))
        self.assertEqual(listed, set(PAGES) - {"SUMMARY.md"})


if __name__ == "__main__":
    unittest.main()
