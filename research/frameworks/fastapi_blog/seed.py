"""Creates the tables and loads the shared blog data written by ../seed/make_seed.py.

Usage: python seed.py [path/to/seed.json]   (default: $SEED_JSON, else ../seed/seed.json)
"""
import json
import os
import sys
from datetime import datetime

from sqlmodel import Session, SQLModel, func, select

from database import BASE_DIR, engine
from models import Author, Comment, Post, PostTag, Tag


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("SEED_JSON", BASE_DIR.parent / "seed" / "seed.json")
    with open(path) as f:
        data = json.load(f)

    SQLModel.metadata.drop_all(engine)
    SQLModel.metadata.create_all(engine)
    with Session(engine) as session:
        session.add_all(Author(**row) for row in data["authors"])
        session.add_all(Tag(**row) for row in data["tags"])
        session.add_all(Post(**row | {"published_at": datetime.fromisoformat(row["published_at"])}) for row in data["posts"])
        session.add_all(PostTag(**row) for row in data["post_tags"])
        session.add_all(Comment(**row | {"created_at": datetime.fromisoformat(row["created_at"])}) for row in data["comments"])
        session.commit()
        counts = [session.exec(select(func.count()).select_from(m)).one() for m in (Author, Post, Comment, Tag, PostTag)]
    engine.dispose()  # closes the last connection, which checkpoints the WAL into blog.db
    print("{} authors, {} posts, {} comments, {} tags, {} post_tags".format(*counts))


if __name__ == "__main__":
    main()
