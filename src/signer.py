"""Signs tokens for the identity demo and the tests, so that claims can be
changed and signed again. The key is two Mersenne primes, which anyone can
work out: never trust it for anything."""

import base64
import hashlib
import json

from sts import SHA256_PREFIX

P, Q, E = 2**521 - 1, 2**607 - 1, 65537
N, D = P * Q, pow(E, -1, (P - 1) * (Q - 1))
SIZE = (N.bit_length() + 7) // 8


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def sign(claims):
    header = {"alg": "RS256", "kid": "demo"}
    message = ".".join(b64(json.dumps(part).encode()) for part in (header, claims))
    digest = SHA256_PREFIX + hashlib.sha256(message.encode()).digest()
    padded = b"\x00\x01" + b"\xff" * (SIZE - len(digest) - 3) + b"\x00" + digest
    return f"{message}.{b64(pow(int.from_bytes(padded, 'big'), D, N).to_bytes(SIZE, 'big'))}"


def edit(token, claims):
    """The same header and signature around other claims."""
    head, _, signature = token.split(".")
    return f"{head}.{b64(json.dumps(claims).encode())}.{signature}"


JWKS = {"keys": [{"kid": "demo", "n": b64(N.to_bytes(SIZE, "big")), "e": b64(E.to_bytes(3, "big"))}]}
