# Trestle (`trestlectl`) AI Agent Playbook

You have access to the **Trestle** MCP server (`trestle_*` tools) and CLI (`trestlectl`), which sanitize exported full-stack and frontend codebases, migrate PostgreSQL databases via pure-Rust binary `COPY`, deploy Dockerlessly to **Neon**, **Fly.io**, and **CruxTala** (primary default frontend provider; Netlify also supported), and manage **GitHub Actions CI/CD** and **multi-layer rollbacks**.

## Strict Security & Credential Guardrails
- **NEVER ask the user to paste secret cloud API tokens (`NEON_API_KEY`, `FLY_API_TOKEN`, `CRUXTALA_API_KEY`, `NETLIFY_AUTH_TOKEN`, `GITHUB_TOKEN`) or database passwords into chat.**
- If `trestle_check_auth` shows any required provider token is missing, instruct the user to run:
  ```bash
  trestlectl auth login
  ```
  in their own terminal so tokens are stored directly in the OS Keychain (`com.tenonwork.trestle`).
- Never print, echo, or commit raw `.env.dev` / `.env.prod` secret values into chat or Git.

## Standard Safe Workflow
1. **Preflight First:** Always call `trestle_check_auth` and `trestle_inspect_folder` (or `trestle_list_portfolio`) before mutating files or provisioning cloud resources.
2. **Sanitize Before Provisioning:** For newly exported folders or `.zip` archives, run `trestle_sanitize_project` first (`provider = "cruxtala"` by default). It strips cloud-IDE runtime shims heuristically, preserves every user application env var into `.env.example`, generates `trestle.toml` / `.trestle-state.json` / `.gitignore` / `Dockerfile`, and is idempotent.
3. **Provisioning — Fresh DB vs Legacy DB Migration:**
   - **Fresh database (no existing data):** Call `trestle_provision_up` **without** `from_db_url`. If `has_alembic == true` and `db_role == "owner"`, the backend runs `alembic upgrade head` automatically on first boot.
   - **Migrating an existing PostgreSQL database:** Pass `from_db_url` to `trestle_provision_up` (or run `trestle_migrate_database` after `up`). Trestle introspects `pg_catalog`, streams binary `COPY` directly into Neon's `DIRECT_DATABASE_URL`, synchronizes `SERIAL`/`IDENTITY` sequences, attaches secondary indexes & Foreign Keys post-`COPY`, and skips `alembic upgrade head` (`schema_source = "migrated_from_url"`).
   - **Multi-service shared database (`consumer`):** Secondary workers/APIs sharing an owner project's database should be initialized via `trestlectl init --use-db-from <owner_dir>`. Consumers never call Neon and never run Alembic DDL.
   - **Frontend-only projects:** Deploy solely to **CruxTala** (`provider = "cruxtala"`, `CRUXTALA_API_KEY`) with zero Neon or Fly.io credentials required.
4. **Zero-Docker GitHub Actions CI/CD (`ci init` & `ci push-secrets`):**
   - After `up --env prod`, guide the user to run `trestlectl ci init --env prod --push-secrets` (which auto-detects `gh auth token` / env token, generates `.github/workflows/trestle-deploy.yml` and `DEPLOY.md`, seeds `v1` baseline in `.trestle-state.json`, and uploads encrypted GitHub Actions secrets).
   - When `.env.prod` changes later, run `trestlectl ci push-secrets --env prod` to update `TRESTLE_ENV_FILE`.
5. **Incremental Redeploys, Releases, Rollbacks & Debugging:**
   - Use `trestle_deploy` with optional `only: "api"` or `only: "web"` for fast code updates.
   - Inspect versioned release history with `trestlectl releases --env <env>` and revert bad releases with `trestlectl rollback --env <env>` (code-only by default; pass `--with-db` only when explicitly rewinding Neon PITR with a safety backup branch).
   - Use `trestle_logs` (`source: "fly"` or `source: "local"`) to diagnose runtime or deployment issues.
