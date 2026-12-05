#!/usr/bin/env node
"use strict";

/**
 * Zero-dependency Node >=18 launcher for `trestlectl`.
 *
 * - Uses 100% Node built-in modules (`node:fs`, `node:path`, `node:os`,
 *   `node:crypto`, `node:https`, `node:child_process`).
 * - Honors `TRESTLECTL_BIN_PATH` for local development and CI testing.
 * - Downloads the platform-specific release binary + `SHA256SUMS.txt` from
 *   GitHub Releases into `~/.trestle/bin/`, verifies the cryptographic SHA-256
 *   digest BEFORE making it executable, and spawns with `stdio: "inherit"`.
 * - NEVER writes to `stdout` so `trestlectl mcp` JSON-RPC 2.0 frames stay pure.
 */

const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const crypto = require("node:crypto");
const https = require("node:https");
const { spawnSync } = require("node:child_process");

const PKG_VERSION = "0.1.0";
const REPO = process.env.TRESTLE_RELEASE_REPO || "tenonworkdev/trestle-extension";
const RELEASE_TAG = process.env.TRESTLE_RELEASE_TAG || `v${PKG_VERSION}`;

function logErr(msg) {
  process.stderr.write(`[trestlectl] ${msg}\n`);
}

function resolveArtifactName() {
  const key = `${process.platform}:${process.arch}`;
  switch (key) {
    case "win32:x64":
      return "trestlectl-x86_64-pc-windows-msvc.exe";
    case "darwin:arm64":
      return "trestlectl-aarch64-apple-darwin";
    case "darwin:x64":
      return "trestlectl-x86_64-apple-darwin";
    case "linux:x64":
      return "trestlectl-x86_64-unknown-linux-musl";
    default:
      throw new Error(
        `Unsupported platform/architecture '${key}'. Supported targets: win32:x64, darwin:arm64, darwin:x64, linux:x64.`
      );
  }
}

function downloadBuffer(url, redirectsLeft = 5) {
  return new Promise((resolve, reject) => {
    const req = https.get(
      url,
      { headers: { "User-Agent": `trestlectl-bootstrap/${PKG_VERSION}` } },
      (res) => {
        if (
          res.statusCode >= 300 &&
          res.statusCode < 400 &&
          res.headers.location
        ) {
          res.resume();
          if (redirectsLeft <= 0) {
            return reject(new Error(`Too many redirects fetching ${url}`));
          }
          return resolve(downloadBuffer(res.headers.location, redirectsLeft - 1));
        }
        if (res.statusCode !== 200) {
          res.resume();
          return reject(
            new Error(`HTTP ${res.statusCode} while downloading ${url}`)
          );
        }
        const chunks = [];
        res.on("data", (chunk) => chunks.push(chunk));
        res.on("end", () => resolve(Buffer.concat(chunks)));
        res.on("error", reject);
      }
    );
    req.on("error", reject);
  });
}

function parseExpectedSha256(sumsText, artifactName) {
  for (const line of sumsText.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    const match = trimmed.match(/^([0-9a-fA-F]{64})\s+\*?(.+)$/);
    if (match && path.basename(match[2].trim()) === artifactName) {
      return match[1].toLowerCase();
    }
  }
  return null;
}

function sha256Hex(buffer) {
  return crypto.createHash("sha256").update(buffer).digest("hex").toLowerCase();
}

async function ensureBinary() {
  if (process.env.TRESTLECTL_BIN_PATH) {
    const override = path.resolve(process.env.TRESTLECTL_BIN_PATH);
    if (!fs.existsSync(override)) {
      throw new Error(`TRESTLECTL_BIN_PATH does not exist: ${override}`);
    }
    return override;
  }

  const trestleHome =
    process.env.TRESTLE_HOME || path.join(os.homedir(), ".trestle");
  const binDir = path.join(trestleHome, "bin");
  const binName = process.platform === "win32" ? "trestlectl.exe" : "trestlectl";
  const versionedBin = path.join(binDir, `${RELEASE_TAG}-${binName}`);
  const stableBin = path.join(binDir, binName);

  if (fs.existsSync(versionedBin)) {
    return versionedBin;
  }

  const artifactName = resolveArtifactName();
  const baseUrl = `https://github.com/${REPO}/releases/download/${RELEASE_TAG}`;
  const sumsUrl = `${baseUrl}/SHA256SUMS.txt`;
  const binUrl = `${baseUrl}/${artifactName}`;

  logErr(`Downloading ${artifactName} (${RELEASE_TAG})...`);
  const [sumsBuf, binBuf] = await Promise.all([
    downloadBuffer(sumsUrl),
    downloadBuffer(binUrl),
  ]);

  const expectedHash = parseExpectedSha256(sumsBuf.toString("utf8"), artifactName);
  if (!expectedHash) {
    throw new Error(
      `SHA256SUMS.txt did not contain a checksum entry for '${artifactName}'.`
    );
  }

  const actualHash = sha256Hex(binBuf);
  if (actualHash !== expectedHash) {
    throw new Error(
      `SHA-256 verification failed for ${artifactName}: expected ${expectedHash}, got ${actualHash}.`
    );
  }

  fs.mkdirSync(binDir, { recursive: true });
  const tmpPath = `${versionedBin}.tmp-${process.pid}`;
  fs.writeFileSync(tmpPath, binBuf);
  if (process.platform !== "win32") {
    fs.chmodSync(tmpPath, 0o755);
  }
  fs.renameSync(tmpPath, versionedBin);

  try {
    fs.copyFileSync(versionedBin, stableBin);
    if (process.platform !== "win32") {
      fs.chmodSync(stableBin, 0o755);
    }
  } catch {
    // Non-fatal if another process currently holds stableBin on Windows
  }

  return versionedBin;
}

async function main() {
  try {
    const binPath = await ensureBinary();
    const args = process.argv.slice(2);
    const result = spawnSync(binPath, args, {
      stdio: "inherit",
      env: process.env,
    });
    if (result.error) {
      throw result.error;
    }
    process.exit(result.status === null ? 1 : result.status);
  } catch (err) {
    logErr(err instanceof Error ? err.message : String(err));
    process.exit(1);
  }
}

main();
