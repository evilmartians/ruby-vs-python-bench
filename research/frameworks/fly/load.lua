-- wrk script: MIX=index|show|api|post|mix, APPKIND=rails|django, COOKIE and TOKEN for the POST.
local mix, kind = os.getenv("MIX") or "mix", os.getenv("APPKIND")
local cookie, token = os.getenv("COOKIE") or "", os.getenv("TOKEN") or ""
local threads, counter = {}, 0
bad = 0

function setup(thread)
  thread:set("id", counter)
  table.insert(threads, thread)
  counter = counter + 1
end

function init(args) math.randomseed(1000 + id) end

local function comment_body()
  if kind == "roda" then
    return "_csrf=" .. token .. "&author_name=Bench&body=Hello+from+the+benchmark"
  end
  if kind == "rails" then
    return "authenticity_token=" .. token .. "&comment%5Bauthor_name%5D=Bench&comment%5Bbody%5D=Hello+from+the+benchmark"
  end
  if kind == "fastapi" then
    return "csrf_token=" .. token .. "&author_name=Bench&body=Hello+from+the+benchmark"
  end
  return "csrfmiddlewaretoken=" .. token .. "&author_name=Bench&body=Hello+from+the+benchmark"
end

function request()
  local r = mix
  if mix == "mix" then
    local x = math.random(100)
    r = (x <= 60 and "index") or (x <= 85 and "show") or (x <= 95 and "api") or "post"
  end
  if r == "index" then return wrk.format("GET", "/posts?page=" .. math.random(80)) end
  if r == "show" then return wrk.format("GET", "/posts/" .. math.random(2000)) end
  if r == "api" then return wrk.format("GET", "/api/posts?page=" .. math.random(80)) end
  -- Rails ties each CSRF token to its form (per-form tokens, on by default), so every POST goes to the
  -- form the token came from: post 1. Both apps get the same target.
  return wrk.format("POST", "/posts/1/comments",
    { ["Content-Type"] = "application/x-www-form-urlencoded", ["Cookie"] = cookie }, comment_body())
end

function response(status, headers, body)
  if status >= 400 then bad = bad + 1 end
end

function done(summary, latency, requests)
  local b = 0
  for _, t in ipairs(threads) do b = b + t:get("bad") end
  local e = summary.errors
  io.write(string.format("RESULT rps=%.1f p50=%.3f p90=%.3f p99=%.3f requests=%d sock_errors=%d http_errors=%d\n",
    summary.requests / (summary.duration / 1e6), latency:percentile(50) / 1000, latency:percentile(90) / 1000,
    latency:percentile(99) / 1000, summary.requests, e.connect + e.read + e.write + e.timeout, b))
end
