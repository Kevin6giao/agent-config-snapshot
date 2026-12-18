<!-- AGENT-MEMORY:BEGIN -->
## Agent memory + project fact - cold-start contract (LLM-readable; order is mandatory)
- STORES: global %USERPROFILE%\.agents\memory (BRIEF.md=rules, MEMORY.md=hot zone, entries/=detail, state/=usage+search-log) | project <project>/fact/ (4 fields per fact/_TEMPLATE.md; rules in fact/_spec.json).
- SESSION START (order):
  1) read %USERPROFILE%\.agents\memory\BRIEF.md (if missing run `am brief`). Do not skip.
  2) run `fact` from the current project (walks up to fact/). If there is no project fact/: run `fact init` once at the project root, then `fact`. Read STATUS (doing/next/blocked), PENDING, FACTS.
  3) before debugging: run `am search "<raw error snippet>"` and `fact grep "<keyword>"`. If a hit solves it, run `am used <id>` (global); `fact show <slug>` for full detail.
- WRITE:
  - project-only conclusion: `fact new <slug>` -> fill summary/confidence/detail/evidence per fact/_TEMPLATE.md -> `fact check` ERR=0 -> report the absolute path to the user and STOP (user reviews; pending-*.md stays until promoted).
  - cross-project and user-approved: `am add ... -failed "..."`; replaced conclusion: add with `-supersedes <old-id>`; same-topic duplicates: `am merge "<title>" --ids id1,id2 ...`. DO NOT `am add` directly without explicit user approval.
- SESSION END (order): overwrite project fact/STATUS.md (`fact status new` creates the shell; write doing/next/blocked) -> `am handoff -note "..." -failed "..." -next "..."`.
- MAINTAIN: `am doctor [--fix]`; `am searches [N]`; `fact check`; `fact index`. Cross-machine: `am export` -> `am import <file>` (id-deduped).
<!-- AGENT-MEMORY:END -->