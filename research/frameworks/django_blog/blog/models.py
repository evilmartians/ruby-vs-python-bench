from django.db import models
from django.urls import reverse
from django.utils import timezone
from django.utils.text import Truncator


class Author(models.Model):
    name = models.CharField(max_length=255)
    email = models.CharField(max_length=255)
    bio = models.TextField()


class Tag(models.Model):
    name = models.CharField(max_length=255, unique=True)


class Post(models.Model):
    author = models.ForeignKey(Author, on_delete=models.CASCADE)
    title = models.CharField(max_length=255)
    slug = models.SlugField(max_length=255, unique=True)
    body = models.TextField()
    published_at = models.DateTimeField(db_index=True)
    comments_count = models.IntegerField(default=0)
    tags = models.ManyToManyField(Tag)

    def get_absolute_url(self):
        return reverse("post_detail", args=[self.pk])

    @property
    def excerpt(self):
        return Truncator(self.body).chars(200)


class Comment(models.Model):
    post = models.ForeignKey(Post, on_delete=models.CASCADE, related_name="comments")
    author_name = models.CharField(max_length=255)
    body = models.TextField(max_length=2000)
    created_at = models.DateTimeField(default=timezone.now)
