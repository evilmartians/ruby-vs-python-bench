"""Counterpart of web/ruby/variants/session_sign_hmac_template.rb: key the HMAC
once, copy it per signature. Everything else is workloads.SessionSign."""
import base64
import hashlib
import hmac
import json

import _run
from workloads import Rng, mix, sentence


class SessionSign:
    SECRET = b"s3cr3t-key-base-for-the-benchmark-0123456789abcdef"

    def __init__(self):
        rng = Rng(8)
        self.sessions = [
            {"user_id": rng.int(100000), "csrf": "%08x%08x" % (rng.int(1 << 30), rng.int(1 << 30)),
             "flash": sentence(rng, 5), "expires_at": 1_800_000_000 + rng.int(86400)}
            for _ in range(500)
        ]
        self.hmac = hmac.new(self.SECRET, digestmod=hashlib.sha256)

    def sign(self, data):
        h = self.hmac.copy()
        h.update(data.encode())
        return h.hexdigest()

    def run(self):
        acc = 0
        for session in self.sessions:
            payload = json.dumps(session, separators=(",", ":")).encode()
            data = base64.urlsafe_b64encode(payload).rstrip(b"=").decode()
            cookie = f"{data}--{self.sign(data)}"
            value, digest = cookie.rsplit("--", 1)
            if not hmac.compare_digest(digest, self.sign(value)):
                raise ValueError("bad signature")
            decoded = json.loads(base64.urlsafe_b64decode(value + "=" * (-len(value) % 4)))
            acc = mix(acc, decoded["user_id"] + len(cookie))
        return acc


if __name__ == "__main__":
    _run.run(SessionSign)
