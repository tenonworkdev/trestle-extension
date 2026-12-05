# Standalone Windows PowerShell installer for trestlectl (by Tenonwork)
# Usage: irm https://raw.githubusercontent.com/tenonworkdev/trestle-extension/main/install.ps1 | iex

$ErrorActionPreference = "Stop"

$Repo = if ($env:TRESTLE_RELEASE_REPO) { $env:TRESTLE_RELEASE_REPO } else { "tenonworkdev/trestle-extension" }
$Tag = if ($env:TRESTLE_RELEASE_TAG) { $env:TRESTLE_RELEASE_TAG } else { "v0.1.0" }
$Artifact = "trestlectl-x86_64-pc-windows-msvc.exe"
$BaseUrl = "https://github.com/$Repo/releases/download/$Tag"

$TrestleHome = if ($env:TRESTLE_HOME) { $env:TRESTLE_HOME } else { Join-Path $HOME ".trestle" }
$BinDir = Join-Path $TrestleHome "bin"
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null

$TmpBin = Join-Path $BinDir "$Artifact.tmp"
$TmpSums = Join-Path $BinDir "SHA256SUMS.txt.tmp"
$FinalBin = Join-Path $BinDir "trestlectl.exe"

function Invoke-DownloadWithRetry {
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][string]$OutFile
    )
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        try {
            Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
            return
        } catch {
            if ($attempt -eq 5) {
                throw "Failed to download $Uri after 5 attempts: $($_.Exception.Message)"
            }
            Start-Sleep -Seconds ($attempt * 2)
        }
    }
}

Write-Host "Downloading trestlectl ($Tag)..." -ForegroundColor Cyan
Invoke-DownloadWithRetry -Uri "$BaseUrl/SHA256SUMS.txt" -OutFile $TmpSums
Invoke-DownloadWithRetry -Uri "$BaseUrl/$Artifact" -OutFile $TmpBin

$SumsLines = Get-Content $TmpSums
$ExpectedLine = $SumsLines | Where-Object { $_ -match ([regex]::Escape($Artifact) + "$") } | Select-Object -First 1
if (-not $ExpectedLine) {
    Remove-Item -Force -ErrorAction SilentlyContinue $TmpBin, $TmpSums
    throw "SHA256SUMS.txt did not contain a checksum for $Artifact"
}
$ExpectedHash = ($ExpectedLine.Trim() -split "\s+")[0].ToLower()
$ActualHash = (Get-FileHash -Path $TmpBin -Algorithm SHA256).Hash.ToLower()

if ($ActualHash -ne $ExpectedHash) {
    Remove-Item -Force -ErrorAction SilentlyContinue $TmpBin, $TmpSums
    throw "SHA-256 verification failed! Expected $ExpectedHash, got $ActualHash"
}

Move-Item -Force $TmpBin $FinalBin
Remove-Item -Force -ErrorAction SilentlyContinue $TmpSums

$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($UserPath -notlike "*$BinDir*") {
    [Environment]::SetEnvironmentVariable("Path", "$UserPath;$BinDir", "User")
    Write-Host "Added $BinDir to User PATH (restart your terminal to pick it up)." -ForegroundColor Yellow
}

Write-Host "Installed trestlectl to $FinalBin (SHA-256 verified)." -ForegroundColor Green
& $FinalBin --version
