from fastapi import FastAPI
from pydantic import BaseModel
app = FastAPI()
class User(BaseModel):
    id: int
    name: str
    email: str
    tags: list[str]
@app.get("/users/{uid}")
async def user(uid: int) -> User:
    return User(id=uid, name=f"user{uid}", email=f"user{uid}@example.com", tags=["a", "b"])
