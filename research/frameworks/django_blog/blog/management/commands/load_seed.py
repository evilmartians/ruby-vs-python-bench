import json
import os

from django.conf import settings
from django.core.management.base import BaseCommand
from django.db import transaction

from blog.models import Author, Comment, Post, Tag


class Command(BaseCommand):
    help = "Loads the shared blog data written by ../seed/make_seed.py"

    def handle(self, *args, **options):
        path = os.environ.get("SEED_JSON", settings.BASE_DIR.parent / "seed" / "seed.json")
        with open(path) as f:
            data = json.load(f)
        with transaction.atomic():
            Author.objects.bulk_create(Author(**row) for row in data["authors"])
            Tag.objects.bulk_create(Tag(**row) for row in data["tags"])
            Post.objects.bulk_create((Post(**row) for row in data["posts"]), batch_size=500)
            Post.tags.through.objects.bulk_create(
                (Post.tags.through(**row) for row in data["post_tags"]), batch_size=2000)
            Comment.objects.bulk_create((Comment(**row) for row in data["comments"]), batch_size=2000)
        self.stdout.write(f"{Author.objects.count()} authors, {Post.objects.count()} posts, "
                          f"{Comment.objects.count()} comments, {Tag.objects.count()} tags")
