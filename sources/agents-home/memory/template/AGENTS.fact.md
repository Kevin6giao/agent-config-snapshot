<!-- FACT:BEGIN -->
## Project memory `fact/` (LLM workflow contract)
- ENTRY: run `fact` first in every session (global CLI; walks up to a dir containing `fact/`). No `fact/` in this project → run `fact init` once at the project root, then `fact`.
- READ: `fact` prints STATUS (doing/next/blocked), PENDING drafts, FACTS (summary + detail markers). Drill down: `fact grep <regex>`, `fact show <slug>`, `fact list`; `fact` truncates, `-All` is full; `fact -Project DIR ...` targets another project.
- WRITE: project-only conclusion → `fact new <slug>` → fill the 4 fields exactly as in `fact/_TEMPLATE.md` (summary / confidence / detail / evidence; rule source `fact/_spec.json`) → `fact check` (clear ERR) → report the absolute path to the user and STOP. User reviews; an agent never runs `am add` without explicit approval.
- SCOPE: cross-project conclusion → `pending-<slug>.md`; after user review `fact promote <name>` prints the dedupe `am search` + complete `am add` command; project-only → rename to `x-` / `q-` / `v-` prefix per `fact/_spec.json`.
- DEDUPE / CHANGE: `am search "<raw error snippet>"` before writing global; after actually adopting a global hit run `am used <id>`. Replaced conclusion → `am add ... -supersedes <old-id>`; same-topic entries → `am merge "<title>" --ids id1,id2 ...`.
- SESSION END: overwrite `fact/STATUS.md` (doing/next/blocked; `fact status new` creates the shell) then `am handoff -note "..." -failed "..." -next "..."`. Long-term conclusions live in `pending-*.md`, STATUS is session-only.
- FORMAT rules are not repeated here: `fact/_spec.json` + `fact/_TEMPLATE.md` are the only sources.
<!-- FACT:END -->