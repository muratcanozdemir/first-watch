"""The book's includes and links resolve, and every output is shown."""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "doc"
PAGES = {p.name: p.read_text() for p in sorted(DOCS.glob("*.md"))}


class BookTest(unittest.TestCase):
    def test_includes_exist_and_are_not_empty(self):
        for name, text in PAGES.items():
            for target in re.findall(r"\{\{#include (.+?)\}\}", text):
                with self.subTest(page=name, include=target):
                    self.assertTrue((DOCS / target).is_file())
                    self.assertTrue((DOCS / target).read_text().strip())

    def test_every_output_is_in_the_book(self):
        book = "".join(PAGES.values())
        for out in (ROOT / "k8s" / "out").glob("*.txt"):
            with self.subTest(output=out.name):
                self.assertIn(f"{{{{#include ../k8s/out/{out.name}}}}}", book)

    def test_summary_lists_every_page(self):
        listed = set(re.findall(r"\]\(([^)]+\.md)\)", PAGES["SUMMARY.md"]))
        self.assertEqual(listed, set(PAGES) - {"SUMMARY.md"})


if __name__ == "__main__":
    unittest.main()
