"""Writes seed.json: the same blog data for the Rails and Django apps (stdlib only, deterministic)."""
import json, random, sys
from datetime import datetime, timedelta, timezone

rng = random.Random(20261225)
WORDS = ("ruby rails python django request response model view template query index cache "
         "server thread process worker route param cookie session token signal stream queue "
         "job mailer upload image record schema column table migration deploy build release "
         "the a of and to in is it that for on with as by at from this be are was an").split()

def sentence(n):
    words = [rng.choice(WORDS) for _ in range(n)]
    return " ".join(words).capitalize() + "."

def paragraph(sentences):
    return " ".join(sentence(rng.randint(6, 16)) for _ in range(sentences))

base = datetime(2026, 1, 1, tzinfo=timezone.utc)
iso = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")
authors = [{"id": i, "name": f"Author {i}", "email": f"author{i}@example.com", "bio": paragraph(2)} for i in range(1, 51)]
tags = [{"id": i, "name": f"tag-{i:02d}"} for i in range(1, 31)]
posts, post_tags, comments = [], [], []
cid = 0
for i in range(1, 2001):
    title = sentence(rng.randint(3, 8))[:-1]
    published = base + timedelta(hours=i * 3, minutes=rng.randint(0, 59))
    n_comments = rng.randint(0, 20)
    posts.append({"id": i, "author_id": rng.randint(1, 50), "title": title, "slug": f"post-{i}",
                  "body": "\n\n".join(paragraph(rng.randint(3, 6)) for _ in range(rng.randint(3, 6))),
                  "published_at": iso(published), "comments_count": n_comments})
    for tag_id in rng.sample(range(1, 31), 3):
        post_tags.append({"post_id": i, "tag_id": tag_id})
    for k in range(n_comments):
        cid += 1
        comments.append({"id": cid, "post_id": i, "author_name": f"Reader {rng.randint(1, 500)}",
                         "body": paragraph(rng.randint(1, 3)), "created_at": iso(published + timedelta(minutes=10 * (k + 1)))})

json.dump({"authors": authors, "tags": tags, "posts": posts, "post_tags": post_tags, "comments": comments},
          open(sys.argv[1] if len(sys.argv) > 1 else "seed.json", "w"))
print(f"{len(authors)} authors, {len(posts)} posts, {len(comments)} comments, {len(tags)} tags, {len(post_tags)} post_tags")
