"""The exchange accepts only what was signed by the trusted key."""

import base64
import hashlib
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "src"))

from sts import SHA256_PREFIX, exchange  # noqa: E402

# Two Mersenne primes make a modulus that is easy to build and of no use for
# anything but a test.
P, Q, E = 2**521 - 1, 2**607 - 1, 65537
N, D = P * Q, pow(E, -1, (P - 1) * (Q - 1))
SIZE = (N.bit_length() + 7) // 8


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def sign(claims):
    message = f"{b64(json.dumps({'alg': 'RS256', 'kid': 'k'}).encode())}.{b64(json.dumps(claims).encode())}"
    digest = SHA256_PREFIX + hashlib.sha256(message.encode()).digest()
    padded = b"\x00\x01" + b"\xff" * (SIZE - len(digest) - 3) + b"\x00" + digest
    return f"{message}.{b64(pow(int.from_bytes(padded, 'big'), D, N).to_bytes(SIZE, 'big'))}"


JWKS = {"keys": [{"kid": "k", "n": b64(N.to_bytes(SIZE, "big")), "e": b64(E.to_bytes(3, "big"))}]}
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
        head, _, signature = sign(GOOD).split(".")
        self.check(f"{head}.{b64(json.dumps({**GOOD, 'sub': 'admin'}).encode())}.{signature}", "refused: bad signature")


if __name__ == "__main__":
    unittest.main()
