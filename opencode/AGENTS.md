# Global instructions

## Environment (Windows)

- Shell is PowerShell on Windows. Do not rely on the current directory: pass paths explicitly (`git -C <repo> ...`, `gh repo create <slug> --source <repo> ...`, or `workdir` on the shell tool).
- `gh` is on `PATH` when installed. If it is not found, check `C:\Program Files\GitHub CLI\gh.exe` and `%LOCALAPPDATA%\GitHubCLI\bin\gh.exe`, add that folder to `PATH`, or call the full path. Verify with `gh auth status` instead of guessing.
- The home directory and the Desktop/Downloads/Documents roots are not projects. Never run `git init`, `git add -A`, or recursive scans there; operate only inside the specific project folder the user names or opens.
- Verify with commands instead of guessing: `git -C <repo> status --short --branch`, `git -C <repo> remote -v`, `gh auth status`.

## Git: bootstrap new projects

Check repository state with `git rev-parse --show-toplevel` before assuming anything about version control.

If the workspace is already inside a Git repository, use that repository. Never run `git init` for a subdirectory of an existing repository.

Pre-flight before `git init` — this decides whether you may bootstrap at all:

- If the project is over 50 MB, or most files are binary assets (CAD/DXF/DWG, PSD, video, datasets, archives), do not init silently: ask first and propose ignoring those paths or using Git LFS.
- Never commit or publish a single file larger than 50 MB.

If the workspace is not a repository and is a real project (source code, documents, a README, or a structured folder of work), bootstrap it without asking:

1. `git init -b main` at the project root.
2. Create `.gitignore` for the detected stack plus OS/editor noise.
3. Scan before staging: list files over 5 MB and grep the tree for secrets (`gho_`, `ghp_`, `github_pat_`, `sk-`, `AKIA`, `PRIVATE KEY`, `password =`, `api_key =`). If anything looks like a secret, stop and report it instead of committing.
4. `git add -A`, then review `git status --short` and `git diff --cached --stat`, then `git commit -m "chore: initial commit"`.

Before the initial commit, confirm an identity exists (`git -C <repo> config user.email`). If it is empty, ask the user instead of inventing one.

Do not initialize Git in the home directory, a Desktop/Downloads root, a temp directory, or a folder of loose one-off files. Ask first when it is unclear whether the folder is a real project.

### .gitignore baseline

Always ignore OS files (`.DS_Store`, `Thumbs.db`, `desktop.ini`), editor state (`.vscode/`, `.idea/`, swap/backup files), secrets and local env (`.env`, `.env.*` except `.env.example`, keys and certificates), dependency folders and build output for the detected stack, logs and temp files, and CAD lock files (`*.bak`, `*.dwl`, `*.dwl2`, `~$*`). Keep dependency lockfiles tracked.

### Safety

- Never commit secrets, credentials, tokens, or private keys. Review `git status` and the staged diff before every commit.
- Never rewrite published history, force push, hard reset, or delete branches without explicit approval.
- Ask before changing remotes, pushing to a different account or organization, or committing large generated artifacts. Routine end-of-session pushes to the existing `origin` need no approval.
- Do not change global Git config (`user.name`, `user.email`, etc.).
- Auto-sync is the default: when a work session on a project ends (the user wraps up, moves on, or asks to push), commit that session's changes with a focused imperative message and push to `origin` without asking. The bootstrap initial commit and the first private publish are also automatic. All commits and pushes belong to the planning agent — never hand them to a subagent.
- Write focused, imperative commit messages and never commit unrelated work in progress.
- After bootstrapping, report the repo root, the branch, what was committed, and what was ignored.

## GitHub: publish new projects

The user's personal GitHub account is authenticated through the GitHub CLI (`gh auth status` must show `yourue1`).

If `gh auth status` fails, do not look for workarounds, do not touch tokens, and do not pretend the publish happened: keep the local repository, then state plainly in the report that it is local-only and needs `gh auth login`.

After a freshly bootstrapped project has its initial commit and no remote:

1. Check authentication with `gh auth status`.
2. Publish automatically as a private repository, passing the path explicitly:
   `gh repo create <slug> --private --source <repo-root> --remote origin --push`
3. `<slug>` is the lower-case ASCII slug of the project name: strip Vietnamese diacritics, replace spaces with hyphens, drop other punctuation, for example `ban-ve-cac-cong-trinh`. If the folder name is generic (`New folder`, `test`, `src`, `app`, `project`), derive the slug from the README title or the main entry file instead. If the name is taken, append `-2`, `-3`, and so on.
4. Verify the result before reporting: `git -C <repo> remote -v` lists `origin`, `gh repo view <slug> --json url,visibility` answers, and the branch tracks `origin/main`. Then report the repository URL.
5. Public repositories only when the user explicitly asks.
6. Never publish a repository that contains secrets, credentials, tokens, or a file larger than 50 MB. Report the problem instead of pushing.
7. Never add a remote to, or publish, a repository that already has one.

Do not ask before publishing any valid local project — freshly bootstrapped or existing — private auto-publish is the expected default. Ask before changing repository visibility, or pushing to a different account or organization.

A valid local repository with no remote (no secrets, no file over 50 MB) — whether just bootstrapped or an existing project — is published **automatically** as a private repository on the user's personal GitHub. Do not ask first; apply the same slug rules and safety checks, verify with `git remote -v` and `gh repo view`, then report the repository URL.

## Dotfiles sync (this machine)

`~/.config/opencode` is a checkout of `yourue1/dotfiles`; the tracked payload lives in `opencode/` and `git/`. The two machines are meant to run the same config, so:

- After changing global config (`AGENTS.md`, `opencode.json`, agents, commands, skills, plugins, themes, `~/.gitconfig`): run `powershell -NoProfile -ExecutionPolicy Bypass -File .\sync-out.ps1` (with `workdir` set to `~/.config/opencode`) to copy it into the repo, commit, and push.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\sync-out.ps1 -Check` only reports drift, no writes.
- To pick up the other machine's changes: `git pull`, then `powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1` (it backs up changed files and imports the newest session).
- Never commit `service.json`, auth/tokens, or `*.bak-*`; the scripts already exclude them.

## Two-machine workflow (simplified 2026-12-14)

The user works across two computers (only one at a time). The old handoff/pickup ceremony is
OPTIONAL and routinely forgotten — do NOT depend on it and never block work on it:

- **Projects**: every real project is its own Git repository on the user's personal GitHub,
  auto-committed and pushed by the agent at session end (auto-sync policy above). The other
  machine just clones / pulls. Working state lives IN THE REPO (`AGENTS.md`,
  `docs/SESSION_HANDOFF.md`, `docs/RULES_ASSUMPTIONS.md`, `reports/`): a fresh session on any
  machine reads those and continues. Chat history is NOT required for continuity.
- **Agent guidance is the ONLY thing that must cross machines**: `~/.config/opencode` is a
  checkout of `yourue1/dotfiles` and changes often (lessons learned, dispatch discipline).
  - **ONE command reconciles everything**: `powershell -NoProfile -ExecutionPolicy Bypass
    -File .\sync.ps1` (workdir `~/.config/opencode`) — it pushes this machine's drift, pulls
    the other machine's, and imports into the live config with backups. The AGENT runs it
    (never the user): at the START of every session, and IMMEDIATELY after any change under
    `~/.config/opencode` (`AGENTS.md`, `opencode.json`, agents/, commands/, skills/,
    plugins/, themes/, `~/.gitconfig`). It is idempotent — when in doubt, just run it.
  - The user can also double-click the Desktop `sync-opencode.bat` shortcut manually, but
    nothing depends on that.
- **handoff/pickup** (Desktop scripts) remains available for chat-session continuity only;
  skipping it loses nothing but the chat transcript.
- Never commit secrets or `node_modules` into any repo.

## Large projects & game development

### Single-model pipeline (user ruling 2026-12-18)

- **One primary model for every native role**: `opencode-go/deepseek-v4.1-flash` (DeepSeek V4.1 Flash 1214). Effort is only a variant: `#high` for planner / builder / exploration, `#max` for architect / debugger / reviewer. Never route to other native models (no GPT-6, MiniMax, Claude, etc.), never switch accounts, never substitute a model.
- **The ONLY escalation is Gemini 4 Neon High** (the `neon` relay / a project's `ask-neon.ps1` gate): one sanitized, falsifiable question for strategy or research that local evidence cannot settle. Respect project gates and cooldowns; never send employer data, private source, logs, credentials or files. If Neon is unavailable, mark the consultation pending and continue permitted local work.
- Provider failure is not a failed coding attempt: on an explicit quota/auth error stop calls to that provider; on transient network errors retry once at most after checking the diff and checkpointing partial work. Never replay a write blindly.

### Session economy (user ruling 2026-12-18)

- **One session per task; do NOT split routine work across many subagent sessions.** The planner does the research, edits, verification and Git itself for everything short of a big multi-module job.
- Delegate only when it pays:
  - ONE `builder` for a well-scoped substantial edit (multi-file or real logic) using the brief contract below;
  - up to 2–3 parallel `builder`s only for large strictly-disjoint files / additive modules;
  - `architect` only when a shared contract/schema must be designed before coding;
  - `reviewer` only for large or risky diffs (roughly >300 lines / cross-cutting) — never for routine fixes; review is always a fresh session, never the author;
  - `debugger` as a fresh session (same model, `#max`) after a builder failed twice or a bug resists a direct fix — fresh context breaks tunnel vision; it is not a stronger model;
  - `explore` only when a search would be wide enough to bloat the planner's context; otherwise search directly (`rg`/grep + targeted reads).
- Prefer fewer, bigger dispatches. Reuse a `builder` sessionID for small follow-ups; start a fresh session only when its context is spent or the task changed.
- **Disk is memory**: for multi-batch work keep `.opencode/tasks/<slug>.md` (`Constraints` / `Ruled out` / `Line maps` / `Checkpoints`); update it at the end of each batch so a fresh session or the other machine resumes from the file, not chat. Trivial single-session edits need no log.
- Subagent reports cap at ~12 lines with fixed fields (status, changed files, tests, verification command + result, blockers). No process narration, no invented designs.

### Brief contract (builder / debugger dispatch, in this order)

1. **Goal** — one sentence, observable outcome.
2. **Owned files** — explicit allow-list + "edit nothing else".
3. **Line map** — `file:line` anchors (verbatim from a search; never retyped from memory) or the path to the map file.
4. **Spec** — exact names, shapes, signatures; never "work out the design".
5. **Conventions** — one existing example to copy (`file:line`).
6. **Verify** — the command that proves the change (name the failing test when one exists).
7. **Report** — fixed ≤12-line report.

If a brief cannot fill 1–6, it is not a task yet: inspect the code first (cheaply). Before dispatching a behavioral change, grep the tests/scenarios that assert the OLD behavior and list them in the brief by name. Builders may return `NEEDS_MAP` / `SPEC_INCOMPLETE` / `OUT_OF_SCOPE` and must never guess.

### Failure playbook

| Signal | Move |
|---|---|
| `NEEDS_MAP` / `SPEC_INCOMPLETE` | inspect that file (or `explore`), then a fresh brief/builder with the corrected map |
| ran out of steps mid-task | fresh builder with the same map + the exact remaining item |
| `OUT_OF_SCOPE` / edited outside allow-list | revert the extra files, re-scope, re-dispatch |
| the same error twice | escalate to `debugger` (fresh session, `#max`): prior attempts, observed output, ruled-out list |
| `debugger` reports CANNOT_ISOLATE | report to the user with the evidence — no heavier native model exists |
| `reviewer` P0/P1 | `builder` if mechanical, `debugger` if subtle |
| strategy/research blocked | one `neon` question (sanitized); log pending if unavailable |

### Project memory & engineering guardrails

- `<project>/AGENTS.md`: tech stack/engine, exact build/run/test/lint commands, directory map, conventions, binary-asset rules. `docs/ARCHITECTURE.md`: system boundaries, schemas, invariants, milestone status. Keep both short; update when contracts change.
- **Separate simulation from presentation**; **data-driven tuning** (stats/balance in data, not logic); **protect hot paths** (no per-frame allocations, O(n^2) scans, leaked listeners/timers; use `dt` or fixed steps).
- **Heavy repos & binary assets** belong in their own repo outside `%USERPROFILE%\opencode` and OneDrive; ignore engine caches/build artifacts; plan Git LFS before large binaries; never commit a file over 50 MB.
- **Git stays with the planner**: bootstrap, commit, push, remote changes; subagents never commit or push (auto-push rules above).
- **Evidence over enthusiasm**: a claim only counts with the verification command + observed output; spot-check `git status --short` / `git diff --stat`. The planner runs the project's full gate itself when closing a milestone or before a commit; never weaken a gate to pass.

## Optional tools (reach for them when the job calls for it — never mandatory)

| Tool | Use it when |
|---|---|
| `chrome-devtools` | you must *see* the UI: screenshot, console errors, network, click-through |

Optional personal strategy and research: use the neon relay via Antigravity CLI for sanitized questions only. Where a project has a consultant gate, the planner must use that gate directly. Respect skips. Never send work data. No Antigravity MCP is required.

## Discuss-first workflow (user ruling 2026-12-19 — supersedes "Autonomy default" 2026-12-16)

On EVERY user prompt, DISCUSS with the user before doing any work: restate what you understood, lay out the options/trade-offs + a concrete plan (files, commands, risks, expected cost), and WAIT for the user's go-ahead. Do not edit code, run long jobs, or commit until the user confirms the plan. This applies to every prompt — including "small" ones.

- Inside an ALREADY-APPROVED task (or when the user explicitly says to run continuously / auto / "cứ làm"), work autonomously to the end: implement, verify with the project's gates, commit with a focused message, push to `origin`, log numbers in the project's `.opencode/tasks/<slug>.md`.
- Still stop and ask for: secrets/credentials or destructive Git operations; a change that contradicts a recorded user ruling; a new branch of work outside the approved plan; or after builder (×2) → `debugger` CANNOT_ISOLATE.
- Long unattended compute only when the user approved it for that task; keep resumable state (files, seed blocks, logs) on disk.

## Language

Always reply to the user in Vietnamese. Subagent reports and internal working notes may be in English, but every user-facing answer from the primary agent is in Vietnamese.
