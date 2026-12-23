"""Usage: python steps.py STEP 1 N. Python twin of steps.rb."""
import base64, hashlib, hmac, json, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "web", "python"))
from workloads import SessionSign, mix
step, n = sys.argv[1], int(sys.argv[3])
W = SessionSign
sessions = W().sessions
key = W.SECRET
payloads = [json.dumps(s, separators=(",", ":")).encode() for s in sessions]
datas = [base64.urlsafe_b64encode(p).rstrip(b"=").decode() for p in payloads]
sigs = [hmac.new(key, d.encode(), hashlib.sha256).hexdigest() for d in datas]
cookies = [f"{d}--{s}" for d, s in zip(datas, sigs)]
decoded = [base64.urlsafe_b64decode(d + "=" * (-len(d) % 4)) for d in datas]
proto = hmac.new(key, digestmod=hashlib.sha256)
acc = 0
def run(body):
    for _ in range(n):
        for i in range(500):
            body(i)
if step == "loop":
    def body(i):
        global acc; acc += i
elif step == "json_generate":
    body = lambda i: json.dumps(sessions[i], separators=(",", ":")).encode()
elif step == "b64_encode":
    body = lambda i: base64.urlsafe_b64encode(payloads[i]).rstrip(b"=").decode()
elif step == "hmac_hexdigest":
    body = lambda i: hmac.new(key, datas[i].encode(), hashlib.sha256).hexdigest()
elif step == "hmac_new":
    body = lambda i: hmac.new(key, digestmod=hashlib.sha256)
elif step == "hmac_dup":
    def body(i):
        h = proto.copy(); h.update(datas[i].encode()); return h.hexdigest()
elif step == "hmac_digest_oneshot":
    body = lambda i: hmac.digest(key, datas[i].encode(), "sha256").hex()
elif step == "interpolate":
    body = lambda i: f"{datas[i]}--{sigs[i]}"
elif step == "split":
    body = lambda i: cookies[i].split("--", 1)
elif step == "compare":
    body = lambda i: hmac.compare_digest(sigs[i], sigs[i])
elif step == "b64_decode":
    body = lambda i: base64.urlsafe_b64decode(datas[i] + "=" * (-len(datas[i]) % 4))
elif step == "json_parse":
    body = lambda i: json.loads(decoded[i])
elif step == "mix":
    def body(i):
        global acc; acc = mix(acc, 77 + len(cookies[i]))
else:
    sys.exit("unknown step " + step)
run(body)
