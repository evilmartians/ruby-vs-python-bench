from django.core.paginator import Paginator
from django.db import transaction
from django.db.models import F
from django.http import JsonResponse
from django.shortcuts import get_object_or_404, redirect, render
from django.views.decorators.http import require_POST

from .forms import CommentForm
from .models import Post

PER_PAGE = 25


def newest_posts():
    return Post.objects.select_related("author").prefetch_related("tags").order_by("-published_at", "-id")


def post_list(request):
    page = Paginator(newest_posts(), PER_PAGE).get_page(request.GET.get("page"))
    return render(request, "blog/post_list.html", {"page": page})


def post_detail(request, pk, form=None):
    post = get_object_or_404(Post.objects.select_related("author").prefetch_related("tags"), pk=pk)
    comments = post.comments.order_by("-created_at", "-id")[:20]
    return render(request, "blog/post_detail.html",
                  {"post": post, "comments": comments, "form": form or CommentForm()},
                  status=200 if form is None else 422)


@require_POST
def comment_create(request, pk):
    post = get_object_or_404(Post, pk=pk)
    form = CommentForm(request.POST)
    if not form.is_valid():
        return post_detail(request, pk, form)
    with transaction.atomic():
        comment = form.save(commit=False)
        comment.post = post
        comment.save()
        Post.objects.filter(pk=post.pk).update(comments_count=F("comments_count") + 1)
    return redirect(post)


def api_post_list(request):
    try:
        page = max(int(request.GET.get("page", 1)), 1)
    except ValueError:
        page = 1
    posts = newest_posts()[(page - 1) * PER_PAGE:page * PER_PAGE]
    return JsonResponse({"page": page, "posts": [
        {
            "id": post.id,
            "title": post.title,
            "slug": post.slug,
            "excerpt": post.excerpt,
            "published_at": post.published_at,
            "author": post.author.name,
            "tags": sorted(tag.name for tag in post.tags.all()),
            "comments_count": post.comments_count,
        }
        for post in posts
    ]})
