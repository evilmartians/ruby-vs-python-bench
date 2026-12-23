"""Counterpart of session_sign_digest_hmac.rb: HMAC-SHA256 written out from
RFC 2104 over _sha2 (HACL*), which does not link OpenSSL. Same construction as
concurrency/sign_probe.py. Everything else is workloads.SessionSign.

Usage: opt/python-main/bin/python3 research/sessionsign/variants/session_sign_sha2_hmac.py SessionSign [iterations] [inner]
"""
import hashlib
import hmac
import os
import sys

import _sha2

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "python_counterparts"))
import _run  # noqa: E402
import workloads  # noqa: E402

KEY = workloads.SessionSign.SECRET.ljust(64, b"\0")
IPAD = bytes(b ^ 0x36 for b in KEY)
OPAD = bytes(b ^ 0x5C for b in KEY)
assert _sha2.sha256(OPAD + _sha2.sha256(IPAD + b"x").digest()).hexdigest() == \
    hmac.new(workloads.SessionSign.SECRET, b"x", hashlib.sha256).hexdigest()


class SessionSign(workloads.SessionSign):
    def sign(self, data):
        return _sha2.sha256(OPAD + _sha2.sha256(IPAD + data.encode()).digest()).hexdigest()


if __name__ == "__main__":
    _run.run(SessionSign)
