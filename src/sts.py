"""A token exchange in miniature: what a cloud checks before it gives a Pod
credentials. It trusts a public key, an issuer, an audience and a subject, and
never talks to the cluster.

    python3 src/sts.py JWKS_FILE ISSUER AUDIENCE SUBJECT < TOKEN
"""

import base64
import hashlib
import json
import sys
import time

# What PKCS#1 v1.5 puts in front of a SHA-256 digest before signing it.
SHA256_PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")


def decode(part):
    return base64.urlsafe_b64decode(part + "=" * (-len(part) % 4))


def number(part):
    return int.from_bytes(decode(part), "big")


def signed_by(key, message, signature):
    """RS256: raise the signature to the public exponent and compare."""
    n, e = number(key["n"]), number(key["e"])
    size = (n.bit_length() + 7) // 8
    if len(signature) != size or int.from_bytes(signature, "big") >= n:
        return False
    digest = SHA256_PREFIX + hashlib.sha256(message).digest()
    expected = b"\x00\x01" + b"\xff" * (size - len(digest) - 3) + b"\x00" + digest
    return pow(int.from_bytes(signature, "big"), e, n).to_bytes(size, "big") == expected


def exchange(token, jwks, issuer, audience, subject, now=None):
    """Return "granted", or "refused: ..." with the first check that failed."""
    head, body, signature = token.strip().split(".")
    header, claims = json.loads(decode(head)), json.loads(decode(body))
    keys = [k for k in jwks["keys"] if k["kid"] == header.get("kid")]
    if header.get("alg") != "RS256" or not keys:
        return "refused: no trusted key for this token"
    if not signed_by(keys[0], f"{head}.{body}".encode(), decode(signature)):
        return "refused: bad signature"
    if claims.get("iss") != issuer:
        return "refused: issuer"
    if audience not in claims.get("aud", []):
        return "refused: audience"
    if claims.get("sub") != subject:
        return "refused: subject"
    if claims.get("exp", 0) <= (time.time() if now is None else now):
        return "refused: expired"
    return "granted"


if __name__ == "__main__":
    path, issuer, audience, subject = sys.argv[1:]
    with open(path) as file:
        print(exchange(sys.stdin.read(), json.load(file), issuer, audience, subject))
