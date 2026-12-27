# Iteration benchmark: how fast can an agent change a web app in each stack?

**Status: draft, December 26, 2026. Nothing has run.**

**Decided December 26:** Go is the compiled stack in the core set, and Rust (Axum) is optional. The spec,
`product.md` and `stacks.md` are published before the first run, and nothing in them changes after it.

## The question

A founder picks a stack for speed of iteration, then changes the product every week. With coding agents
writing most of the code, does the stack still change how fast and how cheaply a change ships?

We claim Ruby on Rails is the fastest stack to iterate in. This benchmark tests that claim against the
stacks founders pick today. We publish the method before any run and the results whatever they are.

**Arguments each way, so the result isn't obvious:**

- For Rails: one convention for where everything goes, a framework that already has sign-in, jobs, email
  and uploads, short code that costs fewer tokens to read and gives smaller diffs to review.
- For Go, TypeScript and Rust: a compiler that reports mistakes before the tests run, an exact signal agents
  use well. More Python and TypeScript than Ruby in model training data.

## Stacks

Each stack starts from its official generator and the libraries its own community guides use, fixed
before the first run and listed in `stacks.md` with versions. We ask a practitioner of each stack to
review the starter and the task wording before we run.

| Stack | Starter | Why it's here |
|---|---|---|
| Rails 8.1 (Ruby 4.1) | `rails new`, defaults | our claim |
| Django 6.1 (Python 3.15) | `django-admin startproject`, defaults | the other full framework |
| Next.js (TypeScript) | `create-next-app`, Prisma, Auth.js | the most common startup choice today |
| Go | `net/http`, sqlc, `html/template`, goose migrations | the "start fast and compiled" choice |
| Optional: Rust (Axum), then FastAPI and Roda | their own starters | if the budget allows |

All use SQLite, so the database is the same everywhere.

## The product

A small B2B task tracker, the kind of app a startup ships first. It has:

- sign-up, sign-in and sign-out;
- organizations with members;
- projects, tasks with a status and an assignee, and comments;
- a JSON API for tasks.

The spec is plain English with acceptance criteria, as a product manager would write it (`product.md`). It
names the routes, the JSON shapes and a `data-test` attribute for each element the tests click, so one
test suite can drive every stack.

## The work

**Build:** the agent builds the product from the spec, starting from the starter.

**Change requests**, each a short ticket:

1. **Add a field everywhere:** tasks get a due date, which shows in lists, is editable, is validated
   (not in the past), and appears in the API.
2. **Permissions:** only a task's creator and org admins can edit it, and members can read it.
3. **A background job that sends email:** inviting a member sends an email with a link that expires in 7 days.
4. **A report:** a page with task counts per status per week, plus a CSV export.
5. **Rename a concept:** "Project" becomes "Board" in the UI, URLs, API and database, with existing data kept.
6. **An integration:** an incoming webhook with an HMAC signature that closes a task.
7. **Live updates:** a task list updates when another user changes a task, without a reload.
8. **A bug report:** "comments disappear when a task is moved to another project". The bug is planted in
   the baseline.

**Two tracks:**

- **Track A, cumulative:** build, then all 8 changes in order, each on the agent's own code. This is what
  a founder lives through. Early mistakes carry forward, as they do in real life.
- **Track B, from a common baseline:** ticket *k* starts from a reviewed implementation of the product with
  tickets 1 to *k*−1 already done, the same starting point for every run in that stack. We write these
  baselines once per stack (an agent drafts, the stack's reviewer checks). This isolates the cost of one
  change from the luck of earlier ones. **Track B is the primary result.** Ticket 8 (the planted bug) runs
  in Track B only.

## The agent

- Claude Code with one pinned model and version, the same settings and permissions for every stack.
- The same prompt template: the ticket text, "make the change and make the tests pass".
- No stack-specific instructions beyond what the starter ships.
- The agent can run the app, its own tests and the public tests. A second agent run (for example Codex)
  would show whether the result depends on the agent. It's optional, budget permitting.
- **5 runs per stack per task**, so we can report spread as well as the median.

## Tests

- **Public tests:** the acceptance criteria as runnable tests, visible to the agent.
- **Hidden tests:** more cases for the same tickets, run only for grading, to catch work that passes the
  public tests without doing the job.
- **Every test is black-box:** HTTP requests and a browser (Playwright) against the running app, the same
  files for every stack. Earlier tickets' tests run again after each change to catch regressions.

## What we measure, for each run

**Primary:** whether the change works (hidden tests pass), and the tokens it took to get there.

**Secondary:**

- wall-clock time, including compiling and running tests;
- cost in dollars;
- agent turns and tool calls;
- diff size: lines changed and files touched, which stands in for review time;
- regressions in earlier tickets;
- final code size in lines and tokens, which is what the next change has to read.

**Optional:** a timed blind review of a sample of diffs by practitioners of each stack, to check whether
diff size tracks review time.

## Analysis

- Per ticket and per stack: median and range over 5 runs, with bootstrap confidence intervals.
- We report every ticket. A stack that wins on average and loses on one ticket shows both.
- A run that doesn't pass the hidden tests counts as a failure, and its tokens still count toward the
  stack's cost.
- All transcripts, diffs and test logs are published.

## Threats to the result

| Threat | What we do |
|---|---|
| We are Ruby people | Publish this spec first, have each starter and ticket reviewed by a practitioner, and publish results either way |
| Starter choice favors one stack | Starters are fixed in advance and reviewed; any stack's reviewer can propose a better one before runs |
| Ticket wording favors Rails vocabulary | Tickets describe product behavior with no framework terms; reviewers check the wording |
| Agent variance | 5 runs per cell, medians, intervals |
| Model or tool updates mid-study | Pin model ID and Claude Code version; run all stacks within the same week |
| Track A path dependence | Track B from common baselines is the primary result |
| Training data volume differs by language | Part of the real answer: it's what a founder gets today. We report it as a factor, not a flaw |

## Cost and time

- **Agent runs:** 4 stacks × 5 runs × (8 in Track A + 8 in Track B), 320 runs. Our rough estimate
  is $1,000 to $2,500 in tokens, to be checked on a pilot.
- **Harness work:** product spec, tests, 8 baselines per stack and the runner, one to two weeks.
- **Pilot first:** Rails and Next.js, tickets 1 and 5, 2 runs each, to check the harness and the cost
  before the full run.

## What we'd claim if Rails wins

"With the same agent, a change to a Rails app passed in X% fewer tokens and Y% less time than the next
stack, with Z% smaller diffs." Each number per ticket, linked to the transcripts.

If Rails doesn't win, we publish that too, and the page doesn't make the iteration claim.
