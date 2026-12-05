# Trestle (`trestlectl`) — 5-Minute Novice Deployment Guide

**Trestle** by Tenonwork is a single pure-Rust CLI (zero Docker required!) that takes any full-stack or frontend project—including AI-studio exports—and launches it to production in minutes:

- **Database:** **Neon PostgreSQL** (serverless Postgres + instant point-in-time recovery)
- **Backend API:** **Fly.io** (zero-Docker OCI image push directly from your machine or GitHub Actions)
- **Frontend Web:** **CruxTala** (R2/Edge hosting with instant delta deploys and 1-click rollbacks; Netlify also supported)
- **CI/CD & Rollbacks:** Automated **GitHub Actions** deploys on `git push`, plus 1-click browser/mobile rollbacks

---

## Step 1 — Install `trestlectl` (1 Command)

Pick your platform (all standalone installers verify SHA-256 checksums automatically):

- **Windows (PowerShell):**
  ```powershell
  irm https://raw.githubusercontent.com/tenonworkdev/trestle-extension/main/install.ps1 | iex
  ```
- **macOS / Linux:**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/tenonworkdev/trestle-extension/main/install.sh | sh
  ```
- **Any OS via npm (`npx`):**
  ```bash
  npx @tenonwork/trestlectl --help
  ```
- **Gemini CLI Extension (AI Agent MCP Tools):**
  ```bash
  gemini extensions install https://github.com/tenonworkdev/trestle-extension
  ```

---

## Step 2 — One-Time Cloud Keys Setup (`trestlectl auth login`)

Run this once on your machine:

```bash
trestlectl auth login
```

Your keys are stored securely in **Windows Credential Manager**, **macOS Keychain**, or **Linux Secret Service** (never saved in plain text inside your project repos).

Where to grab each key (takes ~2 minutes total):

1. **Neon API Key (`NEON_API_KEY`)**
   - Sign in to [console.neon.tech](https://console.neon.tech) -> click your profile icon (top-right) -> **Account settings** -> **API keys** -> **Create new API key**.
2. **Fly.io Organization Token (`FLY_API_TOKEN`)**
   - Sign in to [fly.io/dashboard](https://fly.io/dashboard) -> select your **Organization** -> **Tokens** -> **Create Organization Token** *(use an **Organization Token** so one token covers all apps you launch!)*.
3. **CruxTala API Key (`CRUXTALA_API_KEY`)**
   - Sign in to [platform.cruxtala.app](https://platform.cruxtala.app) -> **API Keys** -> **Create API Key**.

Verify your setup anytime with:
```bash
trestlectl auth status
```

---

## Step 3 — Launch Any Project in 3 Commands

Open a terminal inside your project folder (or point to a `.zip` export):

### 1. Sanitize & Prepare
```bash
trestlectl sanitize .
```
Cleans up AI-studio export shims, scaffolds clean `Dockerfile` / `package.json` / `trestle.toml` / `.gitignore`, and collects required environment variables into `.env.example`.
*(Optional: copy any third-party API keys like Stripe/OpenAI into `.env.prod` before launching.)*

### 2. Provision & Launch to Production
```bash
trestlectl up --env prod
```
- **Migrating an existing PostgreSQL database?** Add `--from-db "postgres://..."` to stream schema + data into Neon automatically.
- **Want custom domains right away?** Add `--api-domain api.yourdomain.com --web-domain app.yourdomain.com` to configure TLS certificates, CORS, and DNS records in one pass.

### 3. Enable Zero-Docker GitHub Actions CI/CD
```bash
trestlectl ci init --env prod --push-secrets
git add .github/workflows/trestle-deploy.yml .trestle-state.json DEPLOY.md
git commit -m "ci: add trestle zero-docker deploy workflow"
git push
```
`ci init` generates `.github/workflows/trestle-deploy.yml` and a repo-local `DEPLOY.md`, auto-detects your GitHub token (via `gh auth login`, env var, or `--github-token`), encrypts your secrets client-side with pure-Rust NaCl, and uploads them to GitHub Actions.

---

## Step 4 — Day-to-Day Changes, Secret Separation & 1-Click Rollbacks

### Everyday Workflow (GitHub Desktop or `git push`)
1. Edit your code locally.
2. Commit & push to `main` (in **GitHub Desktop** or `git push`).
3. GitHub Actions automatically detects what changed:
   - Only `backend/` changed -> deploys **Fly.io** only (`--only api`).
   - Only `frontend/` changed -> deploys **CruxTala** only (`--only web`).
   - Both or `trestle.toml` changed -> deploys the full stack.

### How Secrets Stay Strictly Separated
```text
GitHub Actions Encrypted Vault
 ├── FLY_API_TOKEN      ──┐
 ├── NEON_API_KEY       ──┼── Used ONLY by GitHub Actions runner to deploy
 ├── CRUXTALA_API_KEY   ──┘   (NEVER injected into your live app!)
 │
 └── TRESTLE_ENV_FILE   ───── Hydrated temporarily as `.env.prod` (umask 077),
                              synced to your Fly.io app, and deleted immediately
                              in an `if: always()` cleanup step.
```

To update app environment variables later, edit your local gitignored `.env.prod` and run:
```bash
trestlectl ci push-secrets --env prod
```

### 1-Click Rollbacks (Browser, Mobile, or Terminal)
- **Browser / GitHub Mobile:** Open **Actions -> Trestle Deploy (prod) -> Run workflow** -> choose `action: rollback` (leave `to_version` blank to revert to the previous release, or type `v1`) -> click **Run workflow**.
- **Terminal:**
  ```bash
  trestlectl releases --env prod
  trestlectl rollback --env prod
  ```
  *(Code rollbacks never touch your Neon database. If you also want to rewind Postgres to the exact pre-deploy UTC timestamp, pass `--with-db`—Neon automatically preserves the current database in a safety backup branch first.)*
