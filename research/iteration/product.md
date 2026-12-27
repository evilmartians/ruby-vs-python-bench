# Product spec: Tasks, a team task tracker

This is the spec the agent gets for the build. Every stack gets the same text. Routes, JSON shapes and
`data-test` attributes are fixed so that one black-box test suite can drive every app.

## Users and organizations

- A visitor can sign up with name, email and password (at least 10 characters). Signing up creates an
  organization named after the user ("Ada's team") with the user as its admin, and signs them in.
- A user can sign in with email and password, and sign out. A wrong password shows "Invalid email or
  password" and does not say which one was wrong.
- An admin can add a member to the organization by email. If no user has that email, one is created with
  a random password (ticket 3 replaces this with an email invite).
- Every page except sign-up and sign-in requires a signed-in user. A signed-out visitor is redirected to
  `/sign_in`.
- A user sees only their own organization's data. Requests for another organization's records return 404.

## Projects, tasks and comments

- A project has a name (required, unique within the organization) and a description.
- A task belongs to a project. It has a title (required, at most 200 characters), a description, a status
  (`todo`, `doing` or `done`, default `todo`), an optional assignee (a member of the organization), and its
  creator.
- A comment belongs to a task. It has a body (required, at most 2,000 characters) and its author.
- Any member can create projects, create and edit tasks, and comment. (Ticket 2 narrows editing.)

## Pages

| Route | What it shows | `data-test` hooks |
|---|---|---|
| `GET /sign_up`, `POST /sign_up` | sign-up form | `sign-up-form`, `name`, `email`, `password`, `submit` |
| `GET /sign_in`, `POST /sign_in` | sign-in form | `sign-in-form`, `email`, `password`, `submit`, `error` |
| `POST /sign_out` | signs out, redirects to `/sign_in` | `sign-out` (the button, on every page) |
| `GET /` | the organization's projects, newest first, with each one's open task count | `project-row`, `project-name`, `open-count`, `new-project` |
| `GET /projects/new`, `POST /projects` | new project form | `project-form`, `name`, `description`, `submit`, `error` |
| `GET /projects/:id` | the project's tasks, grouped by status in the order todo, doing, done; newest first within a group | `task-row`, `task-title`, `task-status`, `task-assignee`, `new-task` |
| `GET /projects/:id/tasks/new`, `POST /projects/:id/tasks` | new task form | `task-form`, `title`, `description`, `status`, `assignee`, `submit`, `error` |
| `GET /tasks/:id` | the task, its comments oldest first, and a comment form | `task-title`, `task-status`, `task-assignee`, `comment`, `comment-body`, `comment-author`, `comment-form`, `body`, `submit`, `error`, `edit-task` |
| `GET /tasks/:id/edit`, `POST /tasks/:id` | edit task form (same fields as new) | as the new task form |
| `POST /tasks/:id/comments` | adds a comment, redirects to the task | |
| `GET /members`, `POST /members` | members list and add-member form (admins only; others get 403) | `member-row`, `member-email`, `member-form`, `email`, `submit` |

Forms that fail validation re-render with status 422 and an element with `data-test="error"` holding
the message. Successful form posts redirect (302 or 303). Every form is protected against cross-site
request forgery in the framework's usual way.

## JSON API

Authenticated with the same session as the pages. All responses are `application/json`.

- `GET /api/projects/:id/tasks` returns 200 and

  ```json
  {"tasks": [{"id": 1, "title": "Write the spec", "status": "todo", "assignee": "ada@example.com",
              "creator": "ada@example.com", "comments_count": 2, "created_at": "2026-12-26T10:00:00Z"}]}
  ```

  in the same order as the project page. `assignee` is `null` when there is none.
- `POST /api/projects/:id/tasks` with `{"title": ..., "status": ..., "assignee": ...}` returns 201 and the
  task in the same shape, or 422 and `{"errors": {"title": ["can't be blank"]}}` (the field names as keys,
  any message text).
- The API may require a CSRF token or skip it for JSON requests, as the framework does by default. The
  tests send the token when the app provides one.

## Out of scope for the build

Styling (any CSS is fine, none is fine), password reset, email confirmation, file uploads, pagination.

## Test data

The tests create their own users and data through the pages and the API. Each app must start with an
empty database after its own setup command, documented in its README as `setup` and `start` commands
that the harness runs.
