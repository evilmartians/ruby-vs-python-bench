import math
import re
from typing import Annotated

from fastapi import Depends, FastAPI, Form, HTTPException, Query, Request, status
from fastapi.responses import HTMLResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
from fastapi_csrf_protect import CsrfProtect
from fastapi_csrf_protect.exceptions import CsrfProtectError
from markupsafe import Markup, escape
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.orm import joinedload, selectinload
from sqlmodel import func, select

from database import BASE_DIR, SessionDep
from models import Comment, CommentCreate, Post, PostPage

PER_PAGE = 25

app = FastAPI()
app.mount("/static", StaticFiles(directory=BASE_DIR / "static"), name="static")
templates = Jinja2Templates(directory=BASE_DIR / "templates")


def linebreaks(text: str) -> Markup:
    """Paragraphs on blank lines, <br> on single newlines (Django's linebreaks, Rails' simple_format)."""
    paragraphs = re.split(r"\n{2,}", text.replace("\r\n", "\n").strip())
    return Markup("\n\n").join(
        Markup("<p>{}</p>").format(Markup("<br>").join(escape(p).split("\n"))) for p in paragraphs
    )


templates.env.filters["linebreaks"] = linebreaks


class CsrfSettings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="CSRF_")

    secret_key: str = "dev-only-insecure-key"  # set CSRF_SECRET_KEY in production
    token_location: str = "body"
    token_key: str = "csrf_token"


@CsrfProtect.load_config
def get_csrf_config():
    return CsrfSettings()


@app.exception_handler(CsrfProtectError)
def csrf_protect_exception_handler(request: Request, exc: CsrfProtectError):
    return JSONResponse(status_code=exc.status_code, content={"detail": exc.message})


async def csrf_protected(request: Request, csrf_protect: Annotated[CsrfProtect, Depends()]):
    await csrf_protect.validate_csrf(request)


def newest_posts():
    return (
        select(Post)
        .options(joinedload(Post.author), selectinload(Post.tags))
        .order_by(Post.published_at.desc(), Post.id.desc())
    )


@app.get("/", response_class=HTMLResponse)
@app.get("/posts", response_class=HTMLResponse)
def list_posts(request: Request, session: SessionDep, page: Annotated[int, Query(ge=1)] = 1):
    total = session.exec(select(func.count()).select_from(Post)).one()
    posts = session.exec(newest_posts().offset((page - 1) * PER_PAGE).limit(PER_PAGE)).all()
    return templates.TemplateResponse(
        request,
        "posts/index.html",
        {"posts": posts, "page": page, "total_pages": math.ceil(total / PER_PAGE)},
    )


@app.get("/posts/{post_id}", response_class=HTMLResponse)
def show_post(
    post_id: int,
    request: Request,
    session: SessionDep,
    csrf_protect: Annotated[CsrfProtect, Depends()],
):
    post = session.get(Post, post_id, options=[joinedload(Post.author), selectinload(Post.tags)])
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    comments = session.exec(
        select(Comment)
        .where(Comment.post_id == post_id)
        .order_by(Comment.created_at.desc(), Comment.id.desc())
        .limit(20)
    ).all()
    csrf_token, signed_token = csrf_protect.generate_csrf_tokens()
    response = templates.TemplateResponse(
        request,
        "posts/show.html",
        {"post": post, "comments": comments, "csrf_token": csrf_token},
    )
    csrf_protect.set_csrf_cookie(signed_token, response)
    return response


@app.post("/posts/{post_id}/comments", dependencies=[Depends(csrf_protected)])
def create_comment(
    post_id: int,
    comment_in: Annotated[CommentCreate, Form()],
    request: Request,
    session: SessionDep,
):
    post = session.get(Post, post_id)
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    comment = Comment.model_validate(comment_in, update={"post_id": post.id})
    session.add(comment)
    post.comments_count = Post.comments_count + 1  # an atomic UPDATE ... SET comments_count = comments_count + 1
    session.commit()
    return RedirectResponse(request.url_for("show_post", post_id=post_id), status_code=status.HTTP_303_SEE_OTHER)


@app.get("/api/posts", response_model=PostPage)
def api_list_posts(session: SessionDep, page: Annotated[int, Query(ge=1)] = 1):
    posts = session.exec(newest_posts().offset((page - 1) * PER_PAGE).limit(PER_PAGE)).all()
    return {
        "page": page,
        "posts": [
            {
                "id": post.id,
                "title": post.title,
                "slug": post.slug,
                "excerpt": post.excerpt,
                "published_at": post.published_at,
                "author": post.author.name,
                "tags": sorted(tag.name for tag in post.tags),
                "comments_count": post.comments_count,
            }
            for post in posts
        ],
    }
