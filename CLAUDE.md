# CLAUDE.md

Rails application template: one command creates a new Rails project (API, Monolith or SPA with React + Vite)
that runs **entirely in Docker**, with the latest stable versions of Ruby, Rails, Node, React, Vite, etc.
Nothing is installed on the host. A future use: a Rails API that serves as the backend for shops.

## Main rules
- Talk to the user in **Bulgarian**. **All files are in English** (code, CLAUDE.md, `docs/`), unless the user says otherwise.
- **Commit messages are in English**, with a short subject and a body that briefly says what was added/changed and why.
- **Never `git push` unless the user explicitly says so.** Committing is fine.
- **Never add `Co-Authored-By: Claude ...`** anywhere (commit messages, PR descriptions, or elsewhere).
- **Small commits:** test each step, then make a separate commit.
- **Do not install anything on the host without approval.** Everything runs in Docker containers: the template,
  `rails new`, `bundle`, `npm`, tests. Never use the host's system Ruby (2.6) and never run `gem install` on the host.
- **Latest stable versions:** check them via Docker (e.g. `docker run --rm ruby:slim ruby -v`,
  `docker run --rm node:lts-slim npm view vite version`) and record them in `docs/decisions.md`.
- Passwords, keys and tokens: only in `.env`, never in git or in the chat. Never ask the user to paste them in the chat.

## Docs and when to update them
All four files are in `docs/`, which is **git-ignored (local only)**: they exist only on this machine.
Never `git add -f` them. Commit hashes in `context_session.md` link the docs to git history.

| File | Purpose | Read | Update |
|---|---|---|---|
| `docs/plan.md` | Goal, scope, target architecture, tech stack and versions | At the start of a session, and when unsure about scope | Only when the goal, scope or architecture changes, together with a new entry in `decisions.md` |
| `docs/phases.md` | Phases with checkbox steps (`[ ]` / `[x]`) | At the start of a session (the current phase) | Check off a step when it is done, before committing its code. Add new steps as they come up |
| `docs/decisions.md` | Numbered decisions (`D-001`, ...): date, status (Proposed / Accepted / Superseded), context, decision, consequences | Before changing anything that was already decided | When a choice is made or changed. Never delete entries: mark them `Superseded by D-xxx` and add a new one |
| `docs/context_session.md` | "Current state" block (phase, last done, next step, open questions, blockers), then dated session entries, **newest first** | **First thing in every session** | Before each commit (refresh "Current state"), at the end of a session, and when the user says "запиши сесията" / "save the session" |

- **Session start:** read `docs/context_session.md` ("Current state" + the latest entry), then the current phase
  in `docs/phases.md`. Tell the user in one or two lines where we are and what's next.
- **Session end:** add a new entry on top of the session log in `docs/context_session.md`
  (date, what was done with commit hashes, what is pending, next step) and refresh "Current state".
- Follow-up work goes into `docs/phases.md` (or "Open questions" in `context_session.md`), never into CLAUDE.md.

## Machine
- macOS 13 Ventura, Intel. No Homebrew (it does not support this configuration).
- OrbStack 1.11.3 (the last version for macOS 13). Do not update to 2.x.
- git 2.39 from Apple Command Line Tools. `make` is available.
- System Ruby 2.6 at `/usr/bin/ruby`: do not use it. No Rails and no Node on the host.

## Structure
- `rails_template.rb`: the Rails application template (`rails new -m`).
- `create_app.rb`, `create_app.sh`: current interactive wrappers (they run `rails new` on the host; to be replaced
  by a Docker-based entry point in Phase 1).
- `README.md`: user-facing documentation (to be rewritten for the Docker-only flow).
- `docs/`: local working notes (see above).
