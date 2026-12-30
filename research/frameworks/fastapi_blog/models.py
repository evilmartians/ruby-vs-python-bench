from datetime import datetime, timezone

from sqlmodel import Field, Relationship, SQLModel


class PostTag(SQLModel, table=True):
    __tablename__ = "post_tags"

    post_id: int | None = Field(default=None, foreign_key="posts.id", primary_key=True)
    tag_id: int | None = Field(default=None, foreign_key="tags.id", primary_key=True, index=True)


class Author(SQLModel, table=True):
    __tablename__ = "authors"

    id: int | None = Field(default=None, primary_key=True)
    name: str
    email: str
    bio: str

    posts: list["Post"] = Relationship(back_populates="author")


class Tag(SQLModel, table=True):
    __tablename__ = "tags"

    id: int | None = Field(default=None, primary_key=True)
    name: str = Field(unique=True)

    posts: list["Post"] = Relationship(back_populates="tags", link_model=PostTag)


class Post(SQLModel, table=True):
    __tablename__ = "posts"

    id: int | None = Field(default=None, primary_key=True)
    author_id: int = Field(foreign_key="authors.id", index=True)
    title: str
    slug: str = Field(unique=True)
    body: str
    published_at: datetime = Field(index=True)
    comments_count: int = 0

    author: Author = Relationship(back_populates="posts")
    tags: list[Tag] = Relationship(back_populates="posts", link_model=PostTag)
    comments: list["Comment"] = Relationship(back_populates="post")

    @property
    def excerpt(self) -> str:
        # 200 characters including the ellipsis, like Rails' truncate and Django's Truncator.
        return self.body if len(self.body) <= 200 else self.body[:199] + "…"


class CommentBase(SQLModel):
    author_name: str = Field(min_length=1, max_length=255)
    body: str = Field(min_length=1, max_length=2000)


class Comment(CommentBase, table=True):
    __tablename__ = "comments"

    id: int | None = Field(default=None, primary_key=True)
    post_id: int = Field(foreign_key="posts.id", index=True)
    created_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))

    post: Post = Relationship(back_populates="comments")


class CommentCreate(CommentBase):
    # Blank means missing, as in Rails' presence validation and Django's form fields.
    model_config = {"str_strip_whitespace": True}


class PostSummary(SQLModel):
    id: int
    title: str
    slug: str
    excerpt: str
    published_at: datetime
    author: str
    tags: list[str]
    comments_count: int


class PostPage(SQLModel):
    page: int
    posts: list[PostSummary]
