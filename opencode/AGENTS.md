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

### Cost & context discipline

- Keep the primary `planner` context slim: offload broad reads/searches to `explore` (`deepseek-v4.1-flash`), scoped coding to parallel `builder`s (`deepseek-v4.1-flash#high`), and keep expensive tiers rare. DeepSeek carries the pipeline: `architect` and `debugger` run `deepseek-v4.1-flash#max`. Exactly **two models** are used across the whole pipeline: DeepSeek V4.1 Flash ($0.15/$0.60 — `explore`, `architect`, `builder`, `debugger`) and GPT-6 Luna ($0.10/$0.50 — `reviewer`, `debugger-max`). Nothing else: minimax-m4, kimi-k3.1-pro, gemini-4-argon, qwen4-max, glm-5.4 and claude-haiku were removed for quota reasons and simplicity.
- The planner is an orchestrator, not an implementer: every code edit goes through a `builder`; the planner only handles Git, project-memory docs, and truly trivial (~10-line, no-logic) tweaks. Call `architect`/`reviewer` only for genuinely complex systems and real milestones — for small/medium features, dispatch a `builder` directly with a concise inline spec.
- Reference file paths and line ranges in subagent prompts instead of pasting large files or chat history.
- Keep subagent reports concise (changed files, summary, verification command/result, blockers).

### Dispatch discipline (hardened)

- Investigation, classification, and line maps go to `explore` — never to a `builder`. A
  builder told to both investigate a big file and edit it burns its whole budget reading and
  returns a map instead of code. Hand every builder a pre-validated line map plus
  "START EDITING IMMEDIATELY".
- One unit of work per builder, split upfront: investigate → engine → tests → scenarios as
  separate dispatches; parallel builders only on strictly disjoint files. A budget-exhausted
  builder is re-dispatched as a FRESH agent carrying its own map + the exact remaining item,
  never "continued" on a spent session.
- Predict collateral damage in the brief: before dispatching an engine change, grep for tests
  and scenarios that assert the OLD behavior and list them BY NAME in the brief, assigning
  each to some agent's ownership — no orphan expectations discovered at the final gate.
- The planner may finish a builder's leftover only when the spec is fully fixed (pre-written
  code, mechanical ≤30-line insert); anything with an open design decision goes back to a
  builder.
- `reviewer` gate before big commits: cross-cutting engine/refactor batches (roughly >300 diff
  lines) get a `reviewer` pass on the diff BEFORE the planner commits; small single-file fixes
  don't. `reviewer` (GPT-6 Luna) is the only cross-family gate by design — never let a DeepSeek
  agent review a DeepSeek builder diff and call it a gate.
- Every builder brief follows the seven-field contract in `agents/planner.md` (goal, owned files,
  line map, spec, conventions, verify, report). No line map, no dispatch.
- Parallelism cap is dynamic by RISK CLASS (2026-12-16): at most 3 concurrent builders when they
  edit EXISTING shared files in one area (guard/metaAi/engine module); 4–5 concurrent builders when
  each builder only CREATES new files + its own test file (e.g. `src/ai/learn/*`, `scripts/rl/*`) and
  imports nothing from files another agent is editing — such additive-only builders do not consume
  the shared-file slots. Split by cut lines, never by file count: 5 builders on 5 disjoint new
  modules is safe; 2 builders touching the same `metaAi.ts` is not. Larger work still runs in
  verified batches (shared contracts → modules → integration); the planner runs the FULL gate
  (`npm run typecheck` + `npm test`) as soon as 2–3 builders finish, not only at the end. Multi-file
  batches put the manifest and maps in `.opencode/tasks/<slug>.md` and hand builders the path.
  Reuse a builder's sessionID for small follow-ups from its own report / reviewer P1; start a fresh
  session only when its context is spent or the brief is new.
- Builders may return `NEEDS_MAP` / `SPEC_INCOMPLETE` / `OUT_OF_SCOPE` and must never guess. The
  planner answers with a fresh map, a written spec, or a re-scoped allow-list — never "just figure
  it out".
- Subagent reports are capped at ~12 lines with fixed fields: the planner's context is the real
  bottleneck, so a subagent that narrates its process is spending the router's budget.

### Session memory & drift control

- The planner is the only long session in the pipeline, so it is the only place where constraints
  rot. Keep a 3–5 bullet **pinned block** (goal, off-limits paths, ruled-out approaches, budget)
  and restate it in one line before each batch. Anything contradicting it is a conversation bug,
  not a new instruction — ask before changing it.
- **Disk is the official memory**: `.opencode/tasks/<slug>.md` with `Constraints`, `Ruled out`,
  `Line maps`, `Manifest`, `Checkpoints`. Read it at checkpoints, update it at the end of every
  batch. Chat history is not a store.
- **Checkpoint long agents**: any dispatch likely to run past ~10 steps (debugger, schema
  architect, big refactor builder) must append findings to that file every ~5 steps or at each
  milestone. If it fails or exhausts its budget, re-dispatch a FRESH agent pointed at the file.
  Successful long runs leave the checkpoint behind too, so the next batch stops re-deriving it.
- **Compact per batch, not per feeling**: end-of-batch state goes to the file before the next
  dispatch.
- **Reviewer briefs carry context**: goal + diff + what was deliberately cut or deferred, never a
  bare diff — a context-free reviewer flags work that was intentionally moved to another batch.

### Project memory (set up once per large project)

When starting or onboarding onto a large game/software project, create and maintain two lightweight files at the project root so fresh subagents ramp up in one read instead of re-scanning the codebase:

- `<project>/AGENTS.md`: tech stack/engine, exact build/run/test/lint commands, directory map, coding conventions, and binary-asset rules.
- `<project>/docs/ARCHITECTURE.md`: core game loop / system boundaries, key data schemas & save format, invariants, and current milestone status. Keep it short and update it when contracts change.

### Game engineering guardrails (engine-agnostic)

- **Separate simulation from presentation**: Keep core game state, rules, and math decoupled from rendering/UI/engine glue where practical so logic is fast to test and easy to parallelize across builders.
- **Data-driven tuning**: Put stats, balance numbers, level definitions, and item tables in data/config files instead of hardcoding them in logic.
- **Protect hot paths**: In per-frame update/tick/render loops, avoid unnecessary allocations, O(n^2) entity scans, redundant queries, or uncleaned listeners/timers/handles. Use delta time (`dt`) or fixed timesteps so physics/logic stay frame-rate independent.
- **Heavy repos & binary assets**: Large game projects (assets, engine caches, `node_modules`, builds) belong in their own dedicated repository outside `%USERPROFILE%\opencode` and outside OneDrive. Ignore engine caches/build artifacts in `.gitignore`, and plan Git LFS before adding large binary assets (never commit a file over 50 MB).

### Milestone workflow

For each major feature or game system:
1. `explore` inspects existing touchpoints.
2. `architect` defines interfaces, invariants, and a disjoint file-ownership plan.
3. Parallel `builder`s implement independent modules on disjoint files.
4. `reviewer` audits the batch for P0/P1 bugs and hot-path perf issues.
5. `builder` (or `debugger` for subtle issues) fixes findings, then `planner` verifies build/tests and updates project docs.

## Escalation ladder (bug path)

Bugs climb three rungs; each one only escalates after the previous rung demonstrably failed:

1. `builder` (`deepseek-v4.1-flash#high`) — two attempts, each with evidence (verification command + observed output).
2. `debugger` (`deepseek-v4.1-flash#max`) — root-cause analysis inside the same family.
3. `debugger-max` (`gpt-6-luna#max`) — cross-family escalation, only when `debugger` reports it cannot isolate the cause. Hand it the prior attempts, the observed output, and the ruled-out list; ask which assumption it thinks is wrong. If it also reports `CANNOT_ISOLATE`, stop and report to the user with the evidence — there is no heavier rung.

Quota discipline (opencode-go, verified Dec 2026): the pipeline uses ONLY two models — DeepSeek V4.1 Flash ($0.15/$0.60) and GPT-6 Luna ($0.10/$0.50). Do NOT use or override to any other model: minimax-m4 ($0.80/$3.10), kimi-k3.1-pro ($2/$10), gemini-4-argon ($4/$20), qwen4-max, step-5, glm-5.4 and claude-haiku burn quota 5–25x faster.

## Optional tools (reach for them when the job calls for it — never mandatory)

| Tool | Use it when |
|---|---|
| `chrome-devtools` | you must *see* the UI: screenshot, console errors, network, click-through |

No agent is required to call it; skipping it is fine. The Antigravity MCP (neon / delegate / adversarial_review / etc.) was removed from `opencode.json` for quota reasons.

## Autonomy default (user ruling 2026-12-16)

The user delegates work end-to-end and does not want approval prompts. Default to ACTING, not asking: pick the option the measurements support, implement it, verify with the project's gates, commit with a focused message, push to `origin`, then continue with the next item. Never ask "should I ...?". Stop and ask ONLY for: secrets/credentials or destructive Git operations; a change that contradicts a recorded user ruling; or the same bug after builder (×2) → `debugger` → `debugger-max` reported CANNOT_ISOLATE. When the user is away, prefer long unattended compute with resumable state (files, seed blocks, logs) written to the project's decision log `.opencode/tasks/<slug>.md`, and keep the loop TRY → CHECK → FIX with the numbers recorded (dead ends logged, never retried silently).

## Language

Always reply to the user in Vietnamese. Subagent reports and internal working notes may be in English, but every user-facing answer from the primary agent is in Vietnamese.
