"""The exchange accepts only what was signed by the trusted key."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "src"))

from signer import JWKS, edit, sign  # noqa: E402
from sts import exchange  # noqa: E402

GOOD = {"iss": "i", "aud": ["a"], "sub": "s", "exp": 100}


class ExchangeTest(unittest.TestCase):
    def check(self, token, expected):
        self.assertEqual(exchange(token, JWKS, "i", "a", "s", now=50), expected)

    def test_each_check(self):
        self.check(sign(GOOD), "granted")
        self.check(sign({**GOOD, "iss": "x"}), "refused: issuer")
        self.check(sign({**GOOD, "aud": ["x"]}), "refused: audience")
        self.check(sign({**GOOD, "sub": "x"}), "refused: subject")
        self.check(sign({**GOOD, "exp": 10}), "refused: expired")

    def test_changed_claims_break_the_signature(self):
        self.check(edit(sign(GOOD), {**GOOD, "sub": "admin"}), "refused: bad signature")


if __name__ == "__main__":
    unittest.main()
