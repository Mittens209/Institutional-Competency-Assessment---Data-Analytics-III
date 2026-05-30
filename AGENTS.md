# AGENTS.md — Guidance for AI coding agents

Purpose
- Brief, actionable instructions to help an AI agent be immediately productive in this repository.

Quick facts
- Repository contents: [readME.md](readME.md) and [IA_Preparation_Jeannoel.sql](IA_Preparation_Jeannoel.sql).
- No build or CI scripts detected. There are mostly deliverable documents and a single SQL transformation script.

Agent behavior guidance
- Preserve data safety: do not execute SQL against any live or production database without explicit credentials and confirmation from the user.
- Confirm the SQL dialect before making runnable changes (SQLite / PostgreSQL / SQL Server / BigQuery etc.). If unsure, ask the user.
- Prefer small, reviewable edits with clear rationale in the commit message.
- Link rather than duplicate: reference [readME.md](readME.md) for user-provided context rather than copying it here.
- When proposing automated checks, recommend `sqlfluff` (or similar SQL linter) and ask before adding CI.

When you modify `IA_Preparation_Jeannoel.sql`
- Keep the original script behavior and verification queries intact; preserve comment blocks that document expected row counts and metrics.
- If you change column names, add mapping comments and update downstream verification queries.

Suggested next agent customizations
- `create-sql-lint-skill`: add a skill that runs `sqlfluff` (or configured linter) against SQL files and reports fixes.
- `create-run-instructions`: small instruction file describing how to run the SQL safely (recommended local DB, docker image, or ephemeral sandbox).

If anything here is incorrect or you'd like a different format (e.g., `.github/copilot-instructions.md`), tell me which format you prefer and I'll update accordingly.
