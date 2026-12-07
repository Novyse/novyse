# Legal documents — operations runbook

This directory is the canonical source of the Novyse legal texts. The same files feed the
applications, the website and the backend API. Editing them here is the only supported way to
publish a legal change.

## 1. Files managed here

| File | API endpoint | Website page | Notes |
| --- | --- | --- | --- |
| `legal/terms-of-service.md` | `GET https://auth.novyse.com/legal/tos` | `/legal/terms-of-service` | Hosted service terms. |
| `legal/privacy-policy.md` | `GET https://auth.novyse.com/legal/privacy` | `/legal/privacy-policy` | GDPR privacy policy. |
| `LICENSE` (repository root) | `GET https://auth.novyse.com/legal/license` | `/legal/license` | GNU GPL v3.0 text of the client. |

All three files are bundled in the client as the offline fallback. The backend caches the latest
version in RAM and in Redis, and the landing page renders the API version. Never edit the text on
the landing page or in a client source file: change these files and let the pipeline propagate
them.

## 2. Date headers

Every legal document starts with two dates:

```markdown
**Published:** <date the version currently in force was published>
**Effective:** <Published + 30 days> *(Effective immediately for new accounts created on or after the latest update; effective 30 days after publication for existing accounts)*
```

- **Published** is the date the version **currently in force** was published. Bump it, together
  with `Effective`, on every merge that changes the text or its meaning. It is the date users
  read, the date the Google Play listing is checked against, and the day the 30-day notice is
  counted from: freezing it at the first publication makes the header contradict the notice from
  the second version onward. Nothing is lost: the previous dates and the full history remain in
  Git (`git log -p -- legal/`).
- **Effective** is the date the new version binds **existing** accounts. It is always **30 days
  after the merge to `production`**, which is normally the same as the publication date of the
  update. The parenthetical is part of the header and must stay: new accounts created on or after
  the update accept the new version immediately, existing accounts are bound from `Effective`.
- The sync workflow computes the notification date from the update timestamp and announces
  `+30 days`; the date written in the header must match that announcement.
- A change merged with `[skip-notify]` (typo, formatting, link) keeps the dates: it does not alter
  the text users are bound by. If it alters the meaning, it is material and must bump them.

`LICENSE` is a verbatim licence text: it has no date header and must not be edited.

## 3. Git flow (`production` vs `development`)

`production` is the branch that the backend, the website and the update workflow read, so a legal
commit merged there is **in force immediately**: the clients fetch the texts from the
authentication API, whatever client version asks for them. `development` (the `dev` branch in
day-to-day speech) carries the code `production` does not have yet.

The two directions are not symmetric, and each kind of change has exactly one:

| Change | Direction | How |
| :--- | :--- | :--- |
| Legal texts | `production` → `development` | `git merge origin/production` (same commit) |
| Code | `development` → `production` | only inside a release (`git merge --ff-only`) |

A legal change never makes `development` equal to `production` and never drags code between the
branches. `production` must stay an **ancestor** of `development`: the only exception is the window
between a legal publication and its import, and in that window the release job refuses to run
(`release.yml` prechecks the ancestry).

**A legal change touches `legal/` and nothing else.** The diff of the legal branch must list only
files under `legal/` (plus `LICENSE` when the licence text itself changes). If the diff shows
anything else — generated web assets, iOS files, `pubspec.yaml`, a whole release — the branch is
wrong: recreate it from `production` and copy only the legal files.

1. Never edit `legal/` inside a long-lived feature branch. A feature branch that also changes the
   legal texts makes the diff and the notification summary ambiguous.
2. Create a dedicated branch from **`production`**, named `legal/update-YYYY-MM`
   (for example `legal/update-2026-12`).
3. Edit `legal/terms-of-service.md`, `legal/privacy-policy.md`, `legal/README.md` and/or
   `LICENSE`. Nothing else.
4. Set `Published:` to the merge date (today, not a hypothetical future release) and `Effective:`
   to that date **+ 30 days**.
5. Check the diff before opening the pull request: it must contain legal files only. Then open a
   pull request against `production`, review the text, and **Squash and merge** it.
6. Publish on merge: the squash starts `sync-legal.yml` on that push, which publishes immediately.
   No release is needed, because the clients read the texts from the API.
7. Import the **same commit** into `development` with `git merge origin/production`. Never copy the
   files: a copy creates a second commit with a different SHA, so `production` stays ahead forever
   and the next release can no longer fast-forward.
8. Verify the published endpoints and the in-app notice (or that it was intentionally skipped, see
   below).

### Exact commands

```bash
# 1. Cut the branch from production, never from development.
cd ~/Development/novyse
git fetch origin
git switch -c legal/update-2026-11 origin/production

# 2. Bring in only the legal files you edited (from development, or edit them here).
git checkout development -- legal/terms-of-service.md legal/privacy-policy.md legal/README.md
git status --short              # only paths under legal/

# 3. The diff must be legal only. If it shows anything else, stop and start over.
git diff --stat origin/production...HEAD

# 4. Commit: internal title, then the user-facing English summary.
git commit -m "<internal title>" -m "<user-facing English summary>"
git push -u origin legal/update-2026-11
```

Open the pull request **to `production`** and merge it with **Squash and merge**, keeping title and
body: the workflow reads the head commit of the push on `production`, and with a merge commit the
third line of the message becomes the pull request title, so users would receive the title instead
of the summary. If the branch protection blocks the merge, either wait for its checks (`--auto`)
or, when you are deliberately bypassing it, merge with administrator rights (`--admin`).

```bash
# 5. Import the same commit into development. A merge, never a file copy:
#    `git checkout origin/production -- legal/` creates a second commit with a
#    different SHA, leaves production ahead and breaks the release fast-forward.
git switch development && git pull
git merge origin/production
git push origin development
```

```bash
# 6. production must not be ahead any more.
git rev-list --count development..origin/production   # 0
git diff --stat development origin/production         # empty

# 7. Verify what the API and the users received.
curl -s https://auth.novyse.com/legal | jq '.updatedAt, .hash'
curl -s https://auth.novyse.com/legal/tos | jq -r '.content' | head
```

If the import merge conflicts on `legal/`, someone edited the texts on `development`: abort the
merge and redo the branch. The edit happens on the flow, never on both branches. After the import,
`development..production` is empty again and the release fast-forward works.

Do not force-push `production` after a legal merge: the workflow has already published the
content and the notification cannot be unsent.

## 4. Commit message rules

The commit message is an operational input, not only a Git note. The workflow reads the head
commit of the push and sends its **body** to the users.

```
Short internal Git title

Clear English summary of the legal changes, written for the users.
It can span several lines. It is sent verbatim in the in-app message.
```

- **First line (title):** technical, internal, for Git history. It is **not** sent to users.
  Example: `Update ToS: unilateral modification clause`.
- **Body (from the third line onward):** a clear, plain-English summary of what changed and why.
  This text is sent automatically, through the official Novyse system account, to every existing
  user. Write it for a non-lawyer: no internal jargon, no ticket numbers, no names of
  contributors. The blank second line is required by Git and separates the title from the body.
- **The newest commit touching the legal documents** is read, not blindly `HEAD`. Squash several
  legal commits into one so the summary stays unambiguous.

### `[skip-notify]`

Add `[skip-notify]` anywhere in the commit message when the change must be published but **must
not** notify users. Typical cases: typo fixes, Markdown formatting, link corrections, or a
non-material clarification. The backend still updates its RAM cache, Redis and the API, and the
website and clients receive the new text; no `LEGAL_UPDATE` event is emitted.

### `LICENSE`

A change to `LICENSE` updates `GET /legal/license` but **never** sends a notice: the licence text
is not a contractual or privacy change. A commit that touches only `LICENSE` does not notify even
without `[skip-notify]`. Do not use such a commit to announce a change to the Terms or the Privacy
Policy.

## 5. What happens after the merge

1. The `sync-legal.yml` GitHub Action runs on the push to `production`.
2. It detects the changed files and sends one `POST https://auth.novyse.com/legal` with only the
   changed documents, the commit body as `summary`, and `skipNotify` derived from
   `[skip-notify]`.
3. `authentication` validates the bearer token, merges the received documents with the cached
   ones, writes `legal:docs` to Redis, publishes `legal:sync` so every replica updates its RAM,
   and (unless skipped) publishes a `LEGAL_UPDATE` event.
4. `notify` reads the event, resolves the users with an active in-app notification channel and
   sends the English notice in batches of 50, with a short pause between batches.
5. The clients fetch the new content on the next signup screen open or settings visit, cache it
   locally, and keep serving the bundled copy when offline. The landing page fetches it at build
   time and revalidates it in the browser.

If the action fails (non-2xx response), the deployment is **not** considered done: fix the cause
and re-run it with `workflow_dispatch` (which sends all three files).

## 6. Emergency manual sync

`workflow_dispatch` sends `tos`, `privacy` and `license` together, using the head commit of the
selected branch. Use it only to recover from a failed automatic run. The same rules for the
commit body and `[skip-notify]` apply.

## 7. Checklist for a legal release

- [ ] Branch created from `production`, named `legal/update-YYYY-MM`.
- [ ] Diff contains legal files only (`git diff --stat origin/production...HEAD`).
- [ ] `Published:` = planned merge date, `Effective:` = merge date + 30 days.
- [ ] Header parenthetical about new and existing accounts untouched.
- [ ] Text reviewed by both controllers (Samuele Orazio Durante and Matteo Magnani).
- [ ] Commit title internal; commit body is the user-facing English summary.
- [ ] `[skip-notify]` added only for non-material changes.
- [ ] Squash merged to `production`.
- [ ] `development` imported with `git merge origin/production` (same commit — never
  `git checkout origin/production -- legal/`), and
  `git rev-list --count development..origin/production` prints `0`.
- [ ] Action green; `/legal` returns the new `updatedAt` and `hash`.
- [ ] In-app notice received (or intentionally skipped).
- [ ] Landing page shows the new version.
