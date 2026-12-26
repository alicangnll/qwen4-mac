#Requires -Version 5.1
<#
.SYNOPSIS
  Clean Windows uninstaller for qwen4-mac (Qwen4-35B-A3B & Inkling-2-Mini-Uncensored)
.EXAMPLE
  irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.ps1 | iex
  .\uninstall.ps1 -All -Yes
#>
param(
  [switch]$PurgeModels,
  [switch]$All,
  [switch]$Yes
)

$ErrorActionPreference = "Stop"

$AppRoot    = Join-Path $env:LOCALAPPDATA "qwen4-mac"
$BinDir     = Join-Path $AppRoot "bin"
$ConfDir    = Join-Path $env:USERPROFILE ".config\qwen4-mac"
$ConfigFile = Join-Path $ConfDir "config.env"
$ModelsRoot = Join-Path $env:USERPROFILE "models"

$DoModels = $PurgeModels.IsPresent -or $All.IsPresent -or ($env:PURGE -eq "1") -or ($env:REMOVE_MODELS -eq "1")
$NonInter = $Yes.IsPresent -or ($env:YES -eq "1")

function Say($msg)  { Write-Host "==> " -ForegroundColor Cyan -NoNewline; Write-Host $msg }
function Ok($msg)   { Write-Host "  [OK] " -ForegroundColor Green -NoNewline; Write-Host $msg }
function Warn($msg) { Write-Host "  [!] " -ForegroundColor Yellow -NoNewline; Write-Host $msg }

# Read configured MODEL_DIR before deleting config
$CfgModelDir = ""
if (Test-Path $ConfigFile) {
  $m = Select-String -Path $ConfigFile -Pattern '^MODEL_DIR="?(.*?)"?$' | Select-Object -First 1
  if ($m) { $CfgModelDir = $m.Matches[0].Groups[1].Value }
}

# 1. Stop running processes
Say "Stopping running qwen4 / llama-server processes..."
foreach ($pf in @((Join-Path $ConfDir "server.pid"), (Join-Path $ConfDir "tunnel.pid"))) {
  if (Test-Path $pf) {
    $p = Get-Content $pf -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { Stop-Process -Id ([int]$p) -Force -ErrorAction SilentlyContinue }
  }
}
Get-Process -Name "llama-server" -ErrorAction SilentlyContinue | ForEach-Object {
  Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
  Ok "Stopped llama-server (PID $($_.Id))"
}

# 2. Remove CLI, bundled llama.cpp, TurboQuant, config, and PATH entry
Say "Removing CLI, runtime, TurboQuant, and config..."
if (Test-Path $ConfDir) {
  Remove-Item -Recurse -Force $ConfDir
  Ok "Removed $ConfDir"
}
if (Test-Path $AppRoot) {
  Remove-Item -Recurse -Force $AppRoot
  Ok "Removed $AppRoot"
}
$TurboQuantDir = Join-Path $env:USERPROFILE ".local\lib\turboquant"
if (Test-Path $TurboQuantDir) {
  Remove-Item -Recurse -Force $TurboQuantDir
  Ok "Removed $TurboQuantDir"
}
$LlamaLibLocal = Join-Path $env:USERPROFILE ".local\lib\llama.cpp"
if (Test-Path $LlamaLibLocal) {
  Remove-Item -Recurse -Force $LlamaLibLocal
  Ok "Removed $LlamaLibLocal"
}
$LocalBin = Join-Path $env:USERPROFILE ".local\bin"
foreach ($cli in @((Join-Path $LocalBin "qwen4.ps1"), (Join-Path $LocalBin "qwen4.cmd"))) {
  if (Test-Path $cli) { Remove-Item -Force $cli; Ok "Removed $cli" }
}

$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath) {
  $removeList = @($BinDir.TrimEnd('\'), (Join-Path $env:USERPROFILE ".local\bin").TrimEnd('\'))
  $filtered = ($userPath -split ';' | Where-Object { $_ -and $removeList -notcontains $_.TrimEnd('\') }) -join ';'
  if ($filtered -ne $userPath) {
    [Environment]::SetEnvironmentVariable("Path", $filtered, "User")
    Ok "Cleaned install dirs from User PATH"
  }
}

# 3. Optional: remove downloaded model folders
$foundModels = @()
if ($CfgModelDir -and (Test-Path $CfgModelDir)) { $foundModels += $CfgModelDir }
if (Test-Path $ModelsRoot) {
  Get-ChildItem -Path $ModelsRoot -Directory -ErrorAction SilentlyContinue |
    Where-Object {
      $_.Name -like "Qwen4-35B-A3B-*" -or $_.Name -like "Qwen4-29B-A3B-Pruned-*" -or $_.Name -like "Inkling-2-Mini-Uncensored-*" -or $_.Name -like "Bilge-9B-Talimat-*" -or
      $_.Name -like "Gemma-4-26B-A4B-it-*" -or $_.Name -like "Qwen3.8-27B-*" -or $_.Name -like "NemoChonk-Nano-95B-A7B-*" -or
      $_.Name -like "Qwen3.8-Flash-Next-*" -or $_.Name -like "DeepSeek-V3.2-*" -or $_.Name -like "GLM-5.4-Uncensored-*" -or
      $_.Name -like "GLM-5.3-*" -or $_.Name -like "DeepSeek-V4.1-Flash-*" -or $_.Name -like "Kimi-K3-*"
    } |
    ForEach-Object { if ($foundModels -notcontains $_.FullName) { $foundModels += $_.FullName } }
}

if ($foundModels.Count -gt 0) {
  Write-Host ""
  Say "Found downloaded model directory(s):"
  foreach ($d in $foundModels) {
    $szBytes = (Get-ChildItem -Path $d -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    $szGb = [Math]::Round(($szBytes / 1GB), 2)
    Write-Host "    $d (${szGb} GB)"
  }

  if (-not $DoModels -and -not $NonInter) {
    $ans = Read-Host "Delete these downloaded model files to free disk space? [y/N]"
    if ($ans -match "^[yY](es)?$") { $DoModels = $true }
  }

  if ($DoModels) {
    foreach ($d in $foundModels) {
      Remove-Item -Recurse -Force $d
      Ok "Deleted $d"
    }
  } else {
    Warn "Model files were kept (re-run with -PurgeModels or delete manually to free disk space)."
  }
}

Write-Host ""
Ok "qwen4-mac uninstall complete."
