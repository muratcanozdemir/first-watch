#!/usr/bin/env python3
"""Fetch every external link in the book and fail on the ones that are gone."""

import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LINK = re.compile(r"\]\((https?://[^)\s]+)\)")


def links():
    """Each link, without its fragment, and the pages that have it."""
    found = {}
    for page in [ROOT / "README.md", *sorted((ROOT / "doc").glob("*.md"))]:
        for url in LINK.findall(page.read_text()):
            found.setdefault(url.split("#")[0], set()).add(page.name)
    return found


def problem(url, tries=3):
    """Why the link does not work, or None."""
    request = urllib.request.Request(url, headers={"User-Agent": "link-check"})
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(request, timeout=30):
                return None
        except urllib.error.HTTPError as error:
            why = f"HTTP {error.code}"
            if error.code in (404, 410):
                return why
        except OSError as error:
            why = str(error)
        if attempt + 1 < tries:
            time.sleep(5)
    return why


def main():
    found = links()
    with ThreadPoolExecutor(8) as pool:
        results = dict(zip(found, pool.map(problem, found)))
    broken = {url: why for url, why in results.items() if why}
    for url, why in sorted(broken.items()):
        print(f"{why}: {url} (in {', '.join(sorted(found[url]))})")
    print(f"{len(found)} links, {len(broken)} broken")
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
