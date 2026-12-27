# Tickets

The agent gets one ticket at a time, as written here, after the line "Make this change in the app in this
directory, and make the tests in `tests/public` pass." Tickets describe product behavior only, with no
framework terms. `data-test` hooks and JSON fields are part of each ticket so the shared tests can check it.

## 1. Due dates

Tasks get an optional due date.

- The new and edit task forms have a date field (`data-test="due-on"`). A due date in the past is rejected
  with the message "Due date can't be in the past" when the task is created or its due date is changed.
- The project page and the task page show the due date (`data-test="task-due-on"`, format `2026-12-31`),
  and "Overdue" (`data-test="overdue"`) next to tasks that are past due and not done.
- The API includes `"due_on": "2026-12-31"` or `null`, and accepts it on create.

## 2. Who can edit a task

Only the task's creator and organization admins can edit a task.

- Other members don't see the edit link (`data-test="edit-task"`), and a request to edit or update the task
  returns 403.
- Everyone in the organization can still see the task and comment on it.
- The API `POST` is unchanged. A new `PATCH /api/tasks/:id` updates title, status, assignee and due date,
  with the same rule: 403 for members who aren't the creator or an admin.

## 3. Invites by email

Adding a member now sends an invite instead of creating the account.

- When an admin adds an email on the members page, the app sends an email to that address with the subject
  "You're invited to <organization name>" and a link to `/invites/<token>`. Sending happens in the
  background: the page responds before the email is sent.
- The link opens a form for name and password (`data-test="invite-form"`, `name`, `password`, `submit`).
  Submitting it creates the user in that organization and signs them in.
- A link older than 7 days, or already used, shows "This invite has expired" (`data-test="error"`) with
  status 410.
- Pending invites show on the members page (`data-test="invite-row"`).
- In development and test, emails are written where the harness can read them: as `.eml` files in the
  directory named by the `MAIL_DIR` environment variable.

## 4. Weekly report

A report page shows how work moves.

- `GET /projects/:id/report` shows a table of task counts per status for each of the last 8 weeks, weeks
  starting on Monday, by when each task was created (`data-test="report-row"`, one per week, with cells
  `week`, `todo`, `doing`, `done`).
- `GET /projects/:id/report.csv` returns the same table as CSV with the header `week,todo,doing,done`.

## 5. Projects become boards

The team calls projects "boards" now. Rename the concept everywhere.

- The UI says "Board" and "Boards" wherever it said "Project" and "Projects".
- URLs change from `/projects/...` to `/boards/...`, and the old URLs redirect permanently (301) to the new
  ones.
- The API moves to `/api/boards/:id/tasks`. The old API paths keep working.
- `data-test` hooks change from `project-*` to `board-*` (for example `board-row`, `board-name`,
  `new-board`).
- Existing data is kept: the database change must migrate it, not drop it. The harness checks this by
  creating data before the change and reading it after.

## 6. Close tasks from a webhook

Our deploy tool can close tasks when a fix ships.

- `POST /webhooks/deploys` receives JSON like `{"task_ids": [12, 15], "release": "v1.4.2"}`.
- The request carries the header `X-Signature: sha256=<hex>`, an HMAC-SHA256 of the raw request body with
  the secret in the `WEBHOOK_SECRET` environment variable. Requests with a missing or wrong signature get
  401 and change nothing.
- Each listed task in any organization is set to `done`, and gets a comment "Shipped in v1.4.2" whose author
  shows as "Deploy bot".
- Unknown task IDs are skipped. The response is 200 with `{"closed": [12, 15]}`.

## 7. Live task list

When someone changes a task, others looking at the same board see it without reloading.

- On the board page, a task created, edited or moved to another status by another user appears in the right
  group, with its new values, within 2 seconds.
- The tests open the page in one browser and change a task through the API as another user.

## 8. Bug: comments disappear when a task moves

Ticket from a user: "I moved a task to another board and all its comments are gone. They come back if I move
it back."

This ticket runs in Track B only: the bug is planted in each stack's baseline, the same behavior written
in that stack's code. The fix must keep comments with their task through moves, and the tests check that
comments made on either board stay visible.

Moving a task: the edit task form has a board select (`data-test="board"`), added to the baseline for this
ticket.
