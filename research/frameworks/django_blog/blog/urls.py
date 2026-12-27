from django.urls import path

from . import views

urlpatterns = [
    path("", views.post_list),
    path("posts", views.post_list, name="post_list"),
    path("posts/<int:pk>", views.post_detail, name="post_detail"),
    path("posts/<int:pk>/comments", views.comment_create, name="comment_create"),
    path("api/posts", views.api_post_list, name="api_post_list"),
]
