<!-- AGENT-MEMORY:BEGIN -->
## Agent memory + project fact - cold-start contract (LLM-readable; order is mandatory)
- STORES: global %USERPROFILE%\.agents\memory (BRIEF.md=rules, MEMORY.md=hot zone, entries/=detail, state/=usage+search-log) | project <project>/fact/ (4 fields per fact/_TEMPLATE.md; rules in fact/_spec.json).
- SESSION START (mandatory order; no human gate):
  1) run `am start` — auto review/promote pending, rebuild, print global hot zone + project fact block. If it reports no project fact/: run `fact init` once at the project root, then `am start`.
  2) before debugging: run `am search "<raw error snippet>"` and `fact grep "<keyword>"`. Hit adopted -> `am used <id>`; detail -> `fact show <slug>`.
- WRITE (agent completes end-to-end; do not ask the user to review or promote):
  - project-only conclusion: `fact new <slug>` -> fill summary/confidence/detail/evidence per fact/_TEMPLATE.md -> `fact check` ERR=0. Leave it as pending-<slug>.md; `am review` auto-promotes observed+complete ones to global memory and archives them under fact/.promoted/.
  - cross-project conclusion: `am add <type> "<title>" -symptom "..." -root "..." -fix "..." -verify "..." -failed "..." -source "<where>" -tags a,b`; replaced conclusion: add with `-supersedes <old-id>`; duplicates: `am merge "<title>" --ids id1,id2 ...`.
- SESSION END (order): overwrite project fact/STATUS.md (`fact status new` shell; doing/next/blocked) -> `am handoff -note "..." -failed "..." -next "..."`.
- MAINTAIN (automatic): session start runs review; Windows task AgentMemory-Review runs `am review`; `am doctor --fix`; `am eval`; `am searches [N]`; `fact check`; `fact index`. Cross-machine: `am export` -> `am import <file>` (id-deduped).
- MCP (DSH): `mcp__am__am_start` / `am_brief` / `am_search` / `am_used` / `am_add` / `am_review` / `am_handoff`.
<!-- AGENT-MEMORY:END -->