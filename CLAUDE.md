# Clipnoir

Engineering rules shared with every agent are in **`AGENTS.md`** — read it. **`docs/SPEC.md` is the source of truth** for behavior; update it in the same commit when behavior changes.

## Working with the user
- Talk to the user in **Thai**. Code, comments, commit messages and docs are in English.
- Decisions are the user's; facts are yours to look up.

## Roles: Claude Code leads, Codex CLI implements
- **Claude Code (this agent):** design and decisions with the user, `docs/SPEC.md`, task briefs, code review, verification, commits, and anything that needs the real machine — signing, Keychain, TCC permissions, launching the GUI app, perf/capture measurements.
- **Codex CLI:** writes the code. Claude Code does not write app code itself unless the user says so.

### Loop per task
1. Write a brief to `.handoff/<id>.md` (gitignored): goal, SPEC sections, scope / out of scope, acceptance checks, report format.
2. Run in the background:
   `codex exec -C <repo> -s workspace-write --json -o <scratchpad>/codex/<id>.last.md - < .handoff/<id>.md > <scratchpad>/codex/<id>.events.jsonl`
   Keep the `thread_id` from the first event.
3. Review: `git diff`, build, `make test`, check against SPEC and AGENTS.md rules; run what Codex couldn't (signing, GUI, permissions).
4. Send fixes with `codex exec resume <thread_id> "<feedback>"` until it passes, then commit and report to the user in Thai.

## Environment
macOS 26, Command Line Tools only (no Xcode), Swift 6, Swift Testing (no XCTest). Codex CLI 0.169 with skills `impeccable`, `logo-design`, `diagram-design`.
