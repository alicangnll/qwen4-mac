#Requires -Version 5.1
<#
.SYNOPSIS
  Native Windows CLI launcher & manager for Qwen4-35B-A3B & Inkling-2-Mini-Uncensored
#>
param(
  [Parameter(Position = 0)]
  [string]$Command = "help",
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Rest = @()
)

$ErrorActionPreference = "Stop"
$Qwen4Version = "1.2.13"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$AppRoot    = Join-Path $env:LOCALAPPDATA "qwen4-mac"
$BinDir     = Join-Path $AppRoot "bin"
$LlamaDir   = Join-Path $AppRoot "llama.cpp"
$ConfDir    = Join-Path $env:USERPROFILE ".config\qwen4-mac"
$ConfigFile = Join-Path $ConfDir "config.env"
$PidFile    = Join-Path $ConfDir "server.pid"
$TunnelPid  = Join-Path $ConfDir "tunnel.pid"
$LogFile    = Join-Path $ConfDir "server.log"
$TunnelLog  = Join-Path $ConfDir "tunnel.log"
$ModelsRoot = Join-Path $env:USERPROFILE "models"

$Qwen4Repo           = "unsloth/Qwen4-35B-A3B-GGUF"
$HereticRel          = "OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF/resolve/main/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
$NemotronHierophantRepo = "khimaros/unsloth-NemoChonk-Nano-95B-A7B-Preview-hierophant-LoRA-GGUF"
$NemotronFallbackLoraName = "Mistral-5-Nano-95B-A7B-abliterated-LoRA.gguf"
$NemotronFallbackLoraRel  = "biscet/Mistral-5-Nano-95B-A7B-ABLITERATED-LoRA/resolve/main/$NemotronFallbackLoraName"
$Qwen4AtomicRepo     = "AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF"
$Qwen4RepairLoraName = "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf"
$Qwen4RepairLoraRel  = "$Qwen4AtomicRepo/resolve/main/$Qwen4RepairLoraName"
$InklingRepo         = "AtomicChat/Inkling-2-Mini-Uncensored-GGUF"
$InklingDsparkName   = "dspark-Inkling-2-Mini-Q8_0.gguf"
$BilgeRepo           = "DenizDius/Bilge-9B-Talimat-GGUF"
$BilgeTokenizerKind  = "compat"

function Normalize-ModelId([string]$Raw) {
  $r = if ($Raw) { $Raw.Trim().ToLowerInvariant() } else { "qwen4" }
  switch ($r) {
    { $_ -in @("", "qwen4", "qwen4-35b", "qwen4-35b-a3b", "qwen4-standard", "qwen4-censored", "qwen4-atomic", "qwen4-uncensored", "qwen4-35b-a3b-uncensored") } { return "qwen4" }
    { $_ -in @("qwen4-29b", "qwen4-29b-pruned", "qwen4-pruned", "qwen4-29b-a3b", "qwen4-29b-a3b-pruned", "qwen4-512k") } { return "qwen4-29b" }
    { $_ -in @("inkling", "inkling2", "inkling-2", "inkling-2-mini", "inkling2-mini", "inkling-2-mini-uncensored") } { return "inkling" }
    { $_ -in @("bilge", "bilge-9b", "bilge-talimat", "bilge-9b-talimat") } { return "bilge" }
    { $_ -in @("gemma4", "gemma-4", "gemma-4-26b", "gemma-4-26b-a4b", "gemma4-26b") } { return "gemma4" }
    { $_ -in @("qwen38", "qwen3.8", "qwen38-27b", "qwen3.8-27b") } { return "qwen38" }
    { $_ -in @("nemotron", "nemochonk", "nemotron-95b", "nemochonk-95b", "nemochonk-nano-95b") } { return "nemotron" }
    { $_ -in @("qwen38-flash", "qwen3.8-flash", "qwen38-flash-next", "qwen3.8-flash-next") } { return "qwen38-flash" }
    { $_ -in @("deepseek-v3.2", "deepseek-v3", "deepseek32", "deepseek-v32", "deepseek") } { return "deepseek-v3.2" }
    { $_ -in @("glm-5.4", "glm54", "glm5.4", "glm-5.4-uncensored") } { return "glm-5.4" }
    { $_ -in @("glm-5.3", "glm53", "glm5.3") } { return "glm-5.3" }
    { $_ -in @("deepseek-v4.1", "deepseek-v4", "deepseek41", "deepseek-v41", "deepseek-v4.1-flash") } { return "deepseek-v4.1" }
    { $_ -in @("kimi-k3", "kimik3", "kimi", "kimi3") } { return "kimi-k3" }
    { $_ -in @("qwen3-next", "qwen3-next-80b", "qwen3-next-80b-a3b", "qwen3-next-80b-a3b-instruct", "qwen3next", "qwen3next-80b") } { return "qwen3-next-80b" }
    default { return $null }
  }
}

function Get-ModelCatalogMeta([string]$ModelId) {
  switch ($ModelId) {
    "qwen4-29b"     { return @{ Category="standard"; Display="Qwen4-29B-A3B-Pruned (512K ctx)"; Repo="barozp/Qwen4-29B-A3B-Pruned-GGUF"; DirPrefix="Qwen4-29B-A3B-Pruned"; Alias="qwen4-29b-a3b-pruned"; RecRam=16; MinRam=16; EstDisk=21; Ctx="524288"; Vision=""; Dspark=""; Unc="off"; Quants="IQ1_M" } }
    "qwen3-next-80b" { return @{ Category="standard"; Display="Qwen3-Next-80B-A3B-Instruct (80B MoE / 3B active)"; Repo="unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF"; DirPrefix="Qwen3-Next-80B-A3B-Instruct"; Alias="qwen3-next-80b-a3b"; RecRam=32; MinRam=32; EstDisk=27; Ctx="131072"; Vision=""; Dspark=""; Unc="off"; Quants="UD-IQ2_XXS,UD-IQ3_XXS,UD-Q2_K_XL,UD-Q3_K_XL,IQ4_XS,UD-Q4_K_XL" } }
    "gemma4"        { return @{ Category="standard"; Display="Gemma-4-26B-A4B-it"; Repo="unsloth/gemma-4-26B-A4B-it-GGUF"; DirPrefix="Gemma-4-26B-A4B-it"; Alias="gemma-4-26b-a4b"; RecRam=16; MinRam=16; EstDisk=11; Ctx="131072"; Vision="mmproj-F16.gguf"; Dspark=""; Unc="off"; Quants="UD-IQ2_XXS, UD-IQ2_M, UD-Q2_K_XL, UD-IQ3_S, UD-Q3_K_XL, UD-IQ4_XS, Q4_K_M" } }
    "qwen38"        { return @{ Category="standard"; Display="Qwen3.8-27B"; Repo="unsloth/Qwen3.8-27B-GGUF"; DirPrefix="Qwen3.8-27B"; Alias="qwen3.8-27b"; RecRam=24; MinRam=16; EstDisk=8; Ctx="65536"; Vision="mmproj-F16.gguf"; Dspark=""; Unc="off"; Quants="UD-IQ1_S, UD-IQ2_XXS, UD-IQ2_S, UD-Q2_K_XL, UD-IQ3_XXS, UD-IQ3_S, UD-Q4_K_XL" } }
    "nemotron"      { return @{ Category="workstation"; Display="NemoChonk-Nano-95B-A7B"; Repo="unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF"; DirPrefix="NemoChonk-Nano-95B-A7B"; Alias="nemochonk-nano-95b"; RecRam=36; MinRam=16; EstDisk=28; Ctx="65536"; Vision="mmproj-F16.gguf"; Dspark=""; Unc="off"; Quants="UD-IQ2_XXS, UD-Q2_K_XL, UD-IQ3_XXS, UD-Q3_K_XL, UD-Q4_K_XL" } }
    "qwen38-flash"  { return @{ Category="workstation"; Display="Qwen3.8-Flash-Next"; Repo="unsloth/Qwen3.8-Flash-Next-GGUF"; DirPrefix="Qwen3.8-Flash-Next"; Alias="qwen3.8-flash-next"; RecRam=96; MinRam=24; EstDisk=68; Ctx="65536"; Vision=""; Dspark=""; Unc="off"; Quants="UD-IQ1_S, UD-IQ1_M, UD-Q2_0, UD-IQ2_XS, UD-Q2_K_XL, UD-IQ3_XXS, UD-IQ4_XS" } }
    "deepseek-v3.2" { return @{ Category="mega"; Display="DeepSeek-V3.2 (~685B MoE)"; Repo="unsloth/DeepSeek-V3.2-GGUF"; DirPrefix="DeepSeek-V3.2"; Alias="deepseek-v3.2"; RecRam=256; MinRam=32; EstDisk=165; Ctx="65536"; Vision=""; Dspark=""; Unc="off"; Quants="UD-TQ1_0, UD-IQ1_S, UD-IQ1_M, UD-IQ2_XXS, UD-IQ2_M, UD-Q2_K_XL" } }
    "glm-5.4"       { return @{ Category="mega"; Display="GLM-5.4-Uncensored (glm-loop)"; Repo="AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF"; DirPrefix="GLM-5.4-Uncensored"; Alias="glm-5.4-uncensored"; RecRam=256; MinRam=32; EstDisk=188; Ctx="65536"; Vision=""; Dspark=""; Unc="baked"; Quants="IQ1_M, IQ2_XXS" } }
    "glm-5.3"       { return @{ Category="mega"; Display="GLM-5.3"; Repo="unsloth/GLM-5.3-GGUF"; DirPrefix="GLM-5.3"; Alias="glm-5.3"; RecRam=256; MinRam=64; EstDisk=220; Ctx="65536"; Vision=""; Dspark=""; Unc="off"; Quants="UD-IQ1_S, UD-IQ1_M, UD-IQ2_M, UD-Q2_K_XL, UD-IQ3_XXS, UD-IQ4_XS" } }
    "deepseek-v4.1" { return @{ Category="mega"; Display="DeepSeek-V4.1-Flash"; Repo="unsloth/DeepSeek-V4.1-Flash-1214-GGUF"; DirPrefix="DeepSeek-V4.1-Flash"; Alias="deepseek-v4.1-flash"; RecRam=256; MinRam=64; EstDisk=235; Ctx="65536"; Vision="mmproj-F16.gguf"; Dspark="dspark-DeepSeek-V4.1-Flash-1214-Q8_0.gguf"; Unc="off"; Quants="UD-IQ1_S, UD-IQ1_M, UD-IQ2_XXS, UD-Q2_K_XL, UD-IQ3_XXS, UD-Q4_K_XL" } }
    "kimi-k3"       { return @{ Category="mega"; Display="Kimi-K3 (~1T+ MoE)"; Repo="unsloth/Kimi-K3-GGUF"; DirPrefix="Kimi-K3"; Alias="kimi-k3"; RecRam=512; MinRam=64; EstDisk=470; Ctx="65536"; Vision="mmproj-F16.gguf"; Dspark=""; Unc="off"; Quants="UD-Q1_0, UD-TQ1_0, UD-TQ2_0, UD-IQ1_S, UD-IQ1_M, UD-IQ2_XXS" } }
    default         { return $null }
  }
}

function Get-DefaultQuantForModel([string]$ModelId, [int]$RamGb) {
  switch ($ModelId) {
    "qwen4-29b"     { return "IQ1_M" }
    "gemma4"        { if ($RamGb -ge 32) { return "UD-IQ4_XS" } elseif ($RamGb -ge 24) { return "UD-IQ3_S" } else { return "UD-IQ2_M" } }
    "qwen38"        { if ($RamGb -ge 32) { return "UD-Q4_K_XL" } elseif ($RamGb -ge 24) { return "UD-IQ3_S" } else { return "UD-IQ2_XXS" } }
    "nemotron"      { if ($RamGb -ge 64) { return "UD-Q4_K_XL" } elseif ($RamGb -ge 48) { return "UD-Q2_K_XL" } else { return "UD-IQ2_XXS" } }
    "qwen38-flash"  { if ($RamGb -ge 128) { return "UD-IQ4_XS" } elseif ($RamGb -ge 96) { return "UD-Q2_K_XL" } else { return "UD-IQ1_S" } }
    "deepseek-v3.2" { if ($RamGb -ge 384) { return "UD-IQ2_XXS" } elseif ($RamGb -ge 256) { return "UD-IQ1_S" } else { return "UD-TQ1_0" } }
    "glm-5.4"       { if ($RamGb -ge 256) { return "IQ2_XXS" } else { return "IQ1_M" } }
    "glm-5.3"       { if ($RamGb -ge 384) { return "UD-IQ2_M" } else { return "UD-IQ1_S" } }
    "deepseek-v4.1" { if ($RamGb -ge 384) { return "UD-IQ2_XXS" } else { return "UD-IQ1_S" } }
    "kimi-k3"       { if ($RamGb -ge 640) { return "UD-TQ1_0" } else { return "UD-Q1_0" } }
    default         { return "UD-IQ2_XXS" }
  }
}

function Get-NemotronLoraSpec([string]$Quant) {
  $q = if ($Quant) { $Quant } else { "UD-IQ2_XXS" }
  $matched = @("UD-IQ2_XXS", "UD-Q2_K_XL", "UD-IQ3_XXS", "UD-Q3_K_XL", "UD-Q4_K_XL", "UD-Q8_K_XL")
  if ($q -in $matched) {
    $fn = "NemoChonk-Nano-95B-A7B-Preview-hierophant-$q.gguf"
    return @{ FileName = $fn; Rel = "$NemotronHierophantRepo/resolve/main/$fn"; Label = "Hierophant Uncensored LoRA ($q, ~1.6 MB)" }
  }
  return @{ FileName = $NemotronFallbackLoraName; Rel = $NemotronFallbackLoraRel; Label = "OpenUncensored Abliterated LoRA (~2.3 MB)" }
}

function Ensure-NemotronLora($cfg) {
  $spec = Get-NemotronLoraSpec $cfg.QUANT
  $loraPath = Join-Path $cfg.MODEL_DIR "lora\$($spec.FileName)"
  if (-not (Test-Path $loraPath)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $loraPath) | Out-Null
    $hf = Select-FastestHfEndpoint $spec.Rel
    Write-Host "Downloading $($spec.Label)..."
    Invoke-FastDownload "$hf/$($spec.Rel)" $loraPath
  }
  return $loraPath
}

function Test-Qwen4AtomicModel($cfg) {
  return ($cfg.MODEL -eq "qwen4") -and (($cfg.MODEL_DIR -like "*Qwen4-35B-A3B-Uncensored-*") -or ($cfg.QUANT -like "AD-*"))
}

function Get-RecommendedTurboContext($cfg) {
  if ($cfg.MODEL -eq "bilge") { return 40960 }
  $isBaked = ($cfg.MODEL -eq "inkling")
  if ($isBaked) { return 262144 }
  $ramGb = Get-TotalRamGb
  if (-not (Test-Qwen4AtomicModel $cfg) -and $ramGb -gt 0 -and $ramGb -lt 24 -and $cfg.UNCENSORED -eq "on") {
    return 163840
  }
  return 196608
}

function Load-Config {
  $cfg = @{
    MODEL = "qwen4"; QUANT = "UD-IQ2_XXS"; MODEL_DIR = ""; MODEL_FILE = ""; MMPROJ_FILE = ""; DSPARK_FILE = ""; PLE_FILE = ""
    ENGINE = "turboquant"; LLAMA_SERVER_BIN = ""; LLMTUNING = "off"
    LLAMA_BIN = ""; HOST = "0.0.0.0"; PORT = "8080"; CONTEXT = "81920"; NGL = "99"; SLOTS = "1"
    MTP = "on"; MTP_MAX = "3"; LAZY_MODE = "on"; KV_TYPE = "q8_0"; KV_TYPE_K = ""; KV_TYPE_V = ""
    BATCH_SIZE = ""; UBATCH_SIZE = ""; CACHE_REUSE = "256"; CTX_CHECKPOINTS = ""; REASONING_PRESERVE = "off"; UNCENSORED = "off"; REPAIR_LORA = "off"
    AUTH_USER = ""; AUTH_PASS = ""; ALIAS = ""; EXTRA_ARGS = ""; TUNNEL = "off"
    TUNNEL_MODE = "quick"; TUNNEL_TOKEN = ""; TUNNEL_HOSTNAME = ""
  }
  if (Test-Path $ConfigFile) {
    foreach ($line in Get-Content $ConfigFile) {
      if ($line -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)\s*$') {
        $k = $Matches[1]
        $v = $Matches[2].Trim()
        if ($v.Length -ge 2 -and $v.StartsWith('"') -and $v.EndsWith('"')) {
          $v = $v.Substring(1, $v.Length - 2)
        }
        $cfg[$k] = $v
      }
    }
  }
  if (-not $cfg.KV_TYPE_K) { $cfg.KV_TYPE_K = $cfg.KV_TYPE }
  if (-not $cfg.KV_TYPE_V) { $cfg.KV_TYPE_V = $cfg.KV_TYPE }
  if ($cfg.MODEL -eq "bilge") {
    if (-not $cfg.MODEL_DIR) { $cfg.MODEL_DIR = Join-Path $ModelsRoot "Bilge-9B-Talimat-$BilgeTokenizerKind-$($cfg.QUANT)" }
    if (-not $cfg.MODEL_FILE) { $cfg.MODEL_FILE = Join-Path $cfg.MODEL_DIR "Bilge-9B-Talimat-$BilgeTokenizerKind-$($cfg.QUANT).gguf" }
    if (-not $cfg.ALIAS) { $cfg.ALIAS = "bilge-9b" }
  } elseif ($cfg.MODEL -eq "inkling") {
    if (-not $cfg.MODEL_DIR) { $cfg.MODEL_DIR = Join-Path $ModelsRoot "Inkling-2-Mini-Uncensored-$($cfg.QUANT)" }
    if (-not $cfg.MODEL_FILE) { $cfg.MODEL_FILE = Join-Path $cfg.MODEL_DIR "Inkling-2-Mini-Uncensored-$($cfg.QUANT).gguf" }
    if (-not $cfg.ALIAS) { $cfg.ALIAS = "inkling-2-mini-uncensored" }
    if (-not $cfg.DSPARK_FILE) {
      $candDspark = Join-Path $cfg.MODEL_DIR $InklingDsparkName
      if (Test-Path $candDspark) { $cfg.DSPARK_FILE = $candDspark }
    }
  } elseif (Get-ModelCatalogMeta $cfg.MODEL) {
    $cm = Get-ModelCatalogMeta $cfg.MODEL
    if (-not $cfg.MODEL_DIR) { $cfg.MODEL_DIR = Join-Path $ModelsRoot "$($cm.DirPrefix)-$($cfg.QUANT)" }
    if (-not $cfg.ALIAS) { $cfg.ALIAS = $cm.Alias }
    if ($cm.Dspark -and -not $cfg.DSPARK_FILE) {
      $candD = Join-Path $cfg.MODEL_DIR $cm.Dspark
      if (Test-Path $candD) { $cfg.DSPARK_FILE = $candD }
    }
    if ($cfg.MODEL -eq "qwen4-29b" -and -not $cfg.PLE_FILE) {
      $egDir = Join-Path $cfg.MODEL_DIR "engram"
      if (Test-Path $egDir) {
        $egFound = Get-ChildItem -Path $egDir -Filter "*.gguf*" -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
        if ($egFound) { $cfg.PLE_FILE = $egFound.FullName }
      }
    }
  } else {
    $cfg.MODEL = "qwen4"
    $isQ4Atomic = Test-Qwen4AtomicModel $cfg
    if (-not $cfg.MODEL_DIR) {
      $cfg.MODEL_DIR = if ($isQ4Atomic) { Join-Path $ModelsRoot "Qwen4-35B-A3B-Uncensored-$($cfg.QUANT)" } else { Join-Path $ModelsRoot "Qwen4-35B-A3B-$($cfg.QUANT)" }
    }
    if (-not $cfg.ALIAS) { $cfg.ALIAS = "qwen4-35b-a3b" }
  }
  return $cfg
}

function Set-ConfigKvs([System.Collections.IDictionary]$Pairs) {
  New-Item -ItemType Directory -Force -Path $ConfDir | Out-Null
  $lines = if (Test-Path $ConfigFile) { [System.Collections.Generic.List[string]]@(Get-Content $ConfigFile) } else { New-Object System.Collections.Generic.List[string] }
  foreach ($key in $Pairs.Keys) {
    $val = [string]$Pairs[$key]
    $pattern = "^\s*$([regex]::Escape([string]$key))="
    $found = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -match $pattern) {
        $lines[$i] = "$key=`"$val`""
        $found = $true
      }
    }
    if (-not $found) { [void]$lines.Add("$key=`"$val`"") }
  }
  $lines | Set-Content -Path $ConfigFile -Encoding UTF8
}

function Set-ConfigKv([string]$Key, [string]$Val) {
  $map = [ordered]@{}
  $map[$Key] = $Val
  Set-ConfigKvs $map
}

function Get-ModelPath($cfg) {
  if ($cfg.MODEL_FILE) { return $cfg.MODEL_FILE }
  if ($cfg.MODEL -eq "bilge") {
    return (Join-Path $cfg.MODEL_DIR "Bilge-9B-Talimat-$BilgeTokenizerKind-$($cfg.QUANT).gguf")
  }
  if ($cfg.MODEL -eq "inkling") {
    return (Join-Path $cfg.MODEL_DIR "Inkling-2-Mini-Uncensored-$($cfg.QUANT).gguf")
  }
  $cm = Get-ModelCatalogMeta $cfg.MODEL
  if ($cm) {
    if (Test-Path $cfg.MODEL_DIR) {
      $s1 = Get-ChildItem -Path $cfg.MODEL_DIR -Filter "*-00001-of-*.gguf" -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
      if ($s1) { return $s1.FullName }
      $anyG = Get-ChildItem -Path $cfg.MODEL_DIR -Filter "*.gguf" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "mmproj-*" -and $_.Name -notlike "dspark-*" } | Sort-Object Name | Select-Object -First 1
      if ($anyG) { return $anyG.FullName }
    }
    return (Join-Path $cfg.MODEL_DIR "$($cm.DirPrefix)-$($cfg.QUANT).gguf")
  }
  if (Test-Qwen4AtomicModel $cfg) {
    return (Join-Path $cfg.MODEL_DIR "Qwen4-35B-A3B-Uncensored-$($cfg.QUANT)-00001-of-00002.gguf")
  }
  return (Join-Path $cfg.MODEL_DIR "Qwen4-35B-A3B-$($cfg.QUANT)-00001-of-00002.gguf")
}

function Get-LlamaBin($cfg) {
  if ($cfg.LLAMA_SERVER_BIN) {
    if (Test-Path $cfg.LLAMA_SERVER_BIN) { return $cfg.LLAMA_SERVER_BIN }
    Write-Host "Error: configured LLAMA_SERVER_BIN is not accessible: $($cfg.LLAMA_SERVER_BIN)" -ForegroundColor Red
    Write-Host "Fix it with: qwen4 engine default   (or edit $ConfigFile)"
    exit 1
  }
  if ($cfg.ENGINE -eq "turboquant") {
    $tqCands = @(
      (Join-Path $env:USERPROFILE ".local\lib\turboquant\llama-server.exe"),
      (Join-Path $env:LOCALAPPDATA "qwen4-mac\llama.cpp-turboquant\llama-server.exe"),
      (Join-Path $env:USERPROFILE "Documents\GitHub\TurboTuning\llama-cpp-turboquant\build\bin\llama-server.exe"),
      (Join-Path $env:USERPROFILE "Documents\GitHub\turboquant_plus\llama-cpp-turboquant\build\bin\llama-server.exe")
    )
    $tqFound = $tqCands | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($tqFound) { return $tqFound }
  }
  if ($cfg.LLAMA_BIN -and (Test-Path $cfg.LLAMA_BIN)) { return $cfg.LLAMA_BIN }
  $c1 = Join-Path $LlamaDir "llama-server.exe"
  if (Test-Path $c1) { return $c1 }
  $cmd = Get-Command llama-server.exe -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  throw "llama-server.exe not found. Re-run install.ps1."
}

function Get-LlamaHelpText($bin) {
  try {
    $txt = (& $bin --help 2>&1 | Out-String)
    return $txt -split "`r?`n"
  } catch { return @() }
}

function Test-TurboKv($cfg) {
  try {
    $bin = Get-LlamaBin $cfg
    $help = Get-LlamaHelpText $bin
    $kIdx = -1
    for ($i = 0; $i -lt $help.Count; $i++) {
      if ($help[$i] -match "--cache-type-k") { $kIdx = $i; break }
    }
    if ($kIdx -lt 0) { return $false }
    $window = $help[([Math]::Max(0, $kIdx))..([Math]::Min($help.Count - 1, $kIdx + 4))] -join "`n"
    return ($window -match "turbo4" -or $window -match "turbo3")
  } catch { return $false }
}

function Get-TotalRamGb {
  $b = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).TotalPhysicalMemory
  if ($b) { return [int][Math]::Round($b / 1GB) }
  return 16
}

function Get-TotalVramGb {
  $nvSmi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
  if ($nvSmi) {
    try {
      $lines = (& nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>$null)
      $sumMb = 0
      foreach ($l in $lines) {
        $n = ($l -replace '[^0-9]', '')
        if ($n) { $sumMb += [int]$n }
      }
      if ($sumMb -gt 0) { return [int][Math]::Round($sumMb / 1024.0) }
    } catch {}
  }
  $gpus = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch "Microsoft Basic" }
  $maxGb = 0
  foreach ($g in $gpus) {
    if ($g.AdapterRAM -and $g.AdapterRAM -gt 0) {
      $gb = [int][Math]::Round([double]$g.AdapterRAM / 1GB)
      if ($gb -gt $maxGb) { $maxGb = $gb }
    }
  }
  return $maxGb
}

function Get-FreeDiskGb([string]$TargetPath) {
  try {
    $drive = (Split-Path -Qualifier $TargetPath).TrimEnd(':')
    $psd = Get-PSDrive -Name $drive -ErrorAction Stop
    return [int][Math]::Floor($psd.Free / 1GB)
  } catch { return 0 }
}

function Get-HwFitBadge([int]$RecRam, [int]$MinRam, [int]$EffGb) {
  if ($EffGb -ge $RecRam) { return "[OK]" }
  if ($EffGb -ge $MinRam) { return "[LLMTuning / needs ${RecRam}GB for full speed]" }
  return "[! Requires ${RecRam}GB+ RAM (you have ${EffGb}GB)]"
}

function Get-HfQuantFiles([string]$Repo, [string]$Quant) {
  try {
    $md = Invoke-RestMethod -Uri "https://huggingface.co/api/models/$Repo`?blobs=true" -Headers @{ "User-Agent" = "qwen4-mac" } -ErrorAction Stop
    $matched = @()
    $prefix = "$Quant/"
    foreach ($s in $md.siblings) {
      $fn = [string]$s.rfilename
      if ($fn.StartsWith($prefix) -and $fn.EndsWith(".gguf")) {
        $matched += @{ File = $fn; Size = [int64]$s.size }
      }
    }
    if ($matched.Count -eq 0) {
      $pat = "(?:^|[-_])$([regex]::Escape($Quant))(?:-\d+-of-\d+)?\.gguf$"
      foreach ($s in $md.siblings) {
        $fn = [string]$s.rfilename
        if (-not $fn.Contains("/") -and $fn.EndsWith(".gguf") -and $fn -notmatch "mmproj|dspark|mtp") {
          if ($fn -imatch $pat) {
            $matched += @{ File = $fn; Size = [int64]$s.size }
          }
        }
      }
    }
    if ($matched.Count -eq 0) { return $null }
    $sorted = $matched | Sort-Object { $_.File }
    $sumBytes = [int64]0
    $files = @()
    foreach ($item in $sorted) { $sumBytes += $item.Size; $files += $item.File }
    $totGb = [int][Math]::Ceiling($sumBytes / 1000000000.0)
    return @{ TotalGb = $totGb; Files = $files }
  } catch { return $null }
}

function Test-ModelHardwareGuard([string]$Display, [string]$Quant, [int]$RecRam, [int]$MinRam, [int]$ReqDisk, [string]$Category, [bool]$Force, [bool]$AlreadyDl) {
  $ramGb = Get-TotalRamGb
  $vramGb = Get-TotalVramGb
  $effGb = [Math]::Max($ramGb, $vramGb)
  $diskGb = Get-FreeDiskGb $ModelsRoot
  $warnRam = ($effGb -gt 0 -and $effGb -lt $RecRam)
  $warnDisk = (-not $AlreadyDl -and $diskGb -gt 0 -and $diskGb -lt ($ReqDisk + 4))
  if (-not $warnRam -and -not $warnDisk) { return $true }

  Write-Host ""
  Write-Host "========================================================================" -ForegroundColor Yellow
  Write-Host "  HARDWARE WARNING -- $Display ($Quant) [$Category]" -ForegroundColor Yellow
  Write-Host "========================================================================" -ForegroundColor Yellow
  Write-Host "  Detected (Windows): $ramGb GB RAM | $vramGb GB GPU VRAM | $diskGb GB free disk"
  Write-Host "  Recommended:        $RecRam GB+ RAM/VRAM (full speed) | ~$ReqDisk GB disk"
  if ($warnDisk) {
    Write-Host "  [!] INSUFFICIENT DISK: needs ~$ReqDisk GB (+4 GB headroom), only $diskGb GB free!" -ForegroundColor Red
  }
  if ($warnRam) {
    if ($effGb -lt $MinRam) {
      Write-Host "  [!] INSUFFICIENT MEMORY: below minimum $MinRam GB even with LLMTuning SSD paging." -ForegroundColor Red
    }
    if ($Category -eq "mega") {
      Write-Host "  [!] Frontier 200B-1T+ models require 256-512 GB+ RAM/multi-GPU server for" -ForegroundColor Yellow
      Write-Host "      interactive speed. On $effGb GB RAM, even with LLMTuning, decode will" -ForegroundColor Yellow
      Write-Host "      crawl (~0.2-1 tok/s) or fail to load." -ForegroundColor Yellow
    } else {
      Write-Host "  [!] Model exceeds $effGb GB RAM/VRAM. Requires LLMTuning SSD paging at reduced speed." -ForegroundColor Yellow
    }
    Write-Host "  Tip: Models that fit $effGb GB cleanly -> qwen4, gemma4, qwen38, inkling, bilge"
  }
  Write-Host "========================================================================" -ForegroundColor Yellow

  if ($Force -or $env:FORCE_LARGE -eq "1") {
    Write-Host "Proceeding anyway (--force / FORCE_LARGE=1)." -ForegroundColor Yellow
    return $true
  }
  $ans = Read-Host "Hardware is below recommended specs for $Display ($Quant). Continue anyway? [y/N]"
  if ($ans -match "^[yY](es)?$") { return $true }
  Write-Host "Cancelled. Pick a model matching your hardware with: qwen4 model list"
  return $false
}

function Test-ServerRunning {
  if (Test-Path $PidFile) {
    $p = (Get-Content $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($p -and (Get-Process -Id ([int]$p) -ErrorAction SilentlyContinue)) { return $true }
  }
  return $false
}

function Get-HealthHost($cfg) {
  if ($cfg.HOST -eq "0.0.0.0" -or $cfg.HOST -eq "::") { return "127.0.0.1" }
  return $cfg.HOST
}

function Get-AuthHeaders($cfg) {
  if ($cfg.AUTH_USER -and $cfg.AUTH_PASS) {
    return @{ "Authorization" = "Bearer $($cfg.AUTH_USER):$($cfg.AUTH_PASS)" }
  }
  return @{}
}

function Build-LlamaArgs($cfg) {
  $mpath = Get-ModelPath $cfg
  $argsList = @("-m", $mpath)
  $ramGb = Get-TotalRamGb
  $isBaked = ($cfg.MODEL -eq "inkling")
  $isBilge = ($cfg.MODEL -eq "bilge")
  $isQwen4 = ($cfg.MODEL -eq "qwen4")
  $isQwen4Pruned = ($cfg.MODEL -eq "qwen4-29b")
  if ($isQwen4 -or $isQwen4Pruned) {
    if ($cfg.PLE_FILE -and (Test-Path $cfg.PLE_FILE)) {
      $argsList += @("--ple", $cfg.PLE_FILE)
    }
    $argsList += @("--load-mode", "mmap", "--lazy-mode", $cfg.LAZY_MODE, "-ot", "per_layer_token_embd=CPU")
  } else {
    $argsList += "--jinja"
    if ($cfg.MMPROJ_FILE -and (Test-Path $cfg.MMPROJ_FILE)) {
      $argsList += @("--mmproj", $cfg.MMPROJ_FILE, "--image-max-tokens", "4096")
    }
  }
  $argsList += @(
    "-ngl", $cfg.NGL,
    "-c", $cfg.CONTEXT,
    "-np", $cfg.SLOTS,
    "-fa", "on",
    "-ctk", $cfg.KV_TYPE_K,
    "-ctv", $cfg.KV_TYPE_V,
    "--alias", $cfg.ALIAS,
    "--host", $cfg.HOST,
    "--port", $cfg.PORT,
    "--no-warmup"
  )
  $helpTxt = (Get-LlamaHelpText (Get-LlamaBin $cfg)) -join "`n"
  $nglInt = 0
  [void][int]::TryParse("$($cfg.NGL)", [ref]$nglInt)
  if ($cfg.LLMTUNING -ne "on" -or $nglInt -ge 99) {
    if ($helpTxt -match "--no-turbo-async") { $argsList += "--no-turbo-async" }
  }
  $ramGbArgs = Get-TotalRamGb
  $ctxCp = $cfg.CTX_CHECKPOINTS
  if (-not $ctxCp -and $ramGbArgs -gt 0 -and $ramGbArgs -lt 24) { $ctxCp = "2" }
  if ($cfg.BATCH_SIZE)  { $argsList += @("-b", $cfg.BATCH_SIZE) }
  if ($cfg.UBATCH_SIZE) { $argsList += @("-ub", $cfg.UBATCH_SIZE) }
  if ($cfg.CACHE_REUSE -and [int]$cfg.CACHE_REUSE -gt 0) { $argsList += @("--cache-reuse", $cfg.CACHE_REUSE) }
  if ($ctxCp -and $helpTxt -match "--ctx-checkpoints") { $argsList += @("--ctx-checkpoints", $ctxCp) }
  if ($cfg.AUTH_USER -and $cfg.AUTH_PASS) {
    $argsList += @("--api-key", "$($cfg.AUTH_USER):$($cfg.AUTH_PASS)")
  }
  if (($isQwen4 -or $isQwen4Pruned) -and $cfg.MTP -eq "on") {
    $argsList += @("--spec-type", "draft-mtp", "--spec-draft-n-max", $cfg.MTP_MAX)
    if ($helpTxt -match "--cache-type-k-draft") {
      $argsList += @("-ctkd", $cfg.KV_TYPE_K, "-ctvd", $cfg.KV_TYPE_V)
    }
  } elseif ($cfg.MTP -ne "off" -and $cfg.DSPARK_FILE -and (Test-Path $cfg.DSPARK_FILE)) {
    $dn = if ($cfg.MTP_MAX -and [int]$cfg.MTP_MAX -gt 0) { $cfg.MTP_MAX } else { "3" }
    $argsList += @("--spec-type", "draft-dspark", "-md", $cfg.DSPARK_FILE, "-ngld", $cfg.NGL, "--spec-draft-n-max", $dn)
  }
  if ($cfg.REASONING_PRESERVE -eq "off") {
    $argsList += "--no-reasoning-preserve"
  }
  if ($isBilge) {
    $argsList += @("--reasoning-format", "deepseek-legacy")
  }
  $isQ4Atomic = Test-Qwen4AtomicModel $cfg
  if ($isQ4Atomic) {
    if ($cfg.REPAIR_LORA -eq "on") {
      $loraPath = Join-Path $cfg.MODEL_DIR "lora\$Qwen4RepairLoraName"
      if (-not (Test-Path $loraPath)) {
        New-Item -ItemType Directory -Force -Path (Split-Path $loraPath) | Out-Null
        $hf = if ($env:HF_ENDPOINT) { $env:HF_ENDPOINT.TrimEnd('/') } else { "https://huggingface.co" }
        Write-Host "Downloading AtomicChat Qwen4 Repair LoRA (~3.8 MB)..."
        & curl.exe -fL -C - --retry 5 --retry-delay 2 --progress-bar -o $loraPath "$hf/$Qwen4RepairLoraRel"
      }
      $argsList += @("--lora", $loraPath)
    }
  } elseif ($isQwen4 -and $cfg.UNCENSORED -eq "on") {
    $loraPath = Join-Path $cfg.MODEL_DIR "lora\Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
    if (-not (Test-Path $loraPath)) {
      New-Item -ItemType Directory -Force -Path (Split-Path $loraPath) | Out-Null
      $hf = if ($env:HF_ENDPOINT) { $env:HF_ENDPOINT.TrimEnd('/') } else { "https://huggingface.co" }
      Write-Host "Downloading Heretic-v3 Uncensored LoRA (~190 MB)..."
      & curl.exe -fL -C - --retry 5 --retry-delay 2 --progress-bar -o $loraPath "$hf/$HereticRel"
    }
    $argsList += @("--lora", $loraPath)
  } elseif ($cfg.MODEL -eq "nemotron" -and $cfg.UNCENSORED -eq "on") {
    $loraPath = Ensure-NemotronLora $cfg
    $argsList += @("--lora", $loraPath)
  }
  if ($cfg.EXTRA_ARGS) {
    $argsList += ($cfg.EXTRA_ARGS -split '\s+' | Where-Object { $_ })
  }
  return $argsList
}

function Cmd-Start($subArgs) {
  $cfg = Load-Config
  $daemon = $false
  for ($i = 0; $i -lt $subArgs.Count; $i++) {
    switch ($subArgs[$i]) {
      { $_ -in @("-d", "--daemon") } { $daemon = $true }
      "--ngl"       { $i++; $cfg.NGL = $subArgs[$i] }
      { $_ -in @("-c", "--context") } { $i++; $cfg.CONTEXT = $subArgs[$i] }
      "--host"      { $i++; $cfg.HOST = $subArgs[$i] }
      { $_ -in @("-p", "--port") }    { $i++; $cfg.PORT = $subArgs[$i] }
      "--uncensored" { $cfg.UNCENSORED = "on" }
      "--censored"   { $cfg.UNCENSORED = "off" }
      "--no-thinking" { $cfg.EXTRA_ARGS = "$($cfg.EXTRA_ARGS) --reasoning-budget 0".Trim() }
    }
  }
  $exe = Get-LlamaBin $cfg
  $mpath = Get-ModelPath $cfg
  if (-not (Test-Path $mpath)) {
    Write-Host "Model file not found: $mpath" -ForegroundColor Red
    Write-Host "Download it with: qwen4 model use $($cfg.MODEL) $($cfg.QUANT)"
    exit 1
  }
  if (Test-ServerRunning) {
    $p = Get-Content $PidFile | Select-Object -First 1
    Write-Host "qwen4 is already running (PID $p) at http://$($cfg.HOST):$($cfg.PORT)"
    return
  }
  New-Item -ItemType Directory -Force -Path $ConfDir | Out-Null

  # OOM guard (Windows): model + KV must fit in physically available RAM or the
  # system can commit-charge past RAM+pagefile and hard-crash the machine.
  # Measures free RAM before launch and auto-shrinks context / disables MTP /
  # falls back from n-cpu-moe if the budget is tight.
  if ($cfg.MODEL -ne "inkling") {
    try {
      $osMem = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
      $freeMb = [int]($osMem.FreePhysicalMemory / 1024)
      $totalMb = [int]($osMem.TotalVisibleMemorySize / 1024)
      $modelSizeMb = 0
      try { $modelSizeMb = [int]((Get-Item $mpath -ErrorAction Stop).Length / 1MB) } catch {}
      # $cfg.CONTEXT is a string: PowerShell's * on string x int repeats the string, so
      # "196608" * 2 / 1024 evaluated to 192000192 MB. Cast to int first.
      $ctxTokens = [int]$cfg.CONTEXT
      $kvBudgetMb = [int]($ctxTokens * 2 / 1024)  # turbo4/turbo3: ~2 bytes/token KV
      $headroomMb = $freeMb - $modelSizeMb - $kvBudgetMb - 4096  # 4 GB OS headroom
      if ($headroomMb -lt 0) {
        Write-Host "  [!] OOM guard: only ${freeMb} MB free RAM; model ~${modelSizeMb} MB + KV ~${kvBudgetMb} MB exceeds budget." -ForegroundColor Yellow
        # Step 1: shrink context until KV fits
        while ($headroomMb -lt 0 -and $ctxTokens -gt 16384) {
          $ctxTokens = $ctxTokens - 16384
          if ($ctxTokens -lt 16384) { $ctxTokens = 16384 }
          $cfg.CONTEXT = [string]$ctxTokens
          $kvBudgetMb = [int]($ctxTokens * 2 / 1024)
          $headroomMb = $freeMb - $modelSizeMb - $kvBudgetMb - 4096
        }
        Write-Host "  [!] OOM guard: CONTEXT reduced to $($cfg.CONTEXT) tokens." -ForegroundColor Yellow
        # Step 2: still tight? drop MTP (draft head RAM)
        if ($headroomMb -lt 0 -and $cfg.MTP -eq "on") {
          $cfg.MTP = "off"; $cfg.MTP_MAX = "0"
          Write-Host "  [!] OOM guard: MTP disabled." -ForegroundColor Yellow
        }
        # Step 3: still tight? drop n-cpu-moe overcommit (CPU-side experts live in RAM)
        if ($headroomMb -lt 0 -and $cfg.EXTRA_ARGS -match "n-cpu-moe") {
          $cfg.EXTRA_ARGS = ($cfg.EXTRA_ARGS -replace "--n-cpu-moe\s+\d+", "")
          Write-Host "  [!] OOM guard: --n-cpu-moe removed (experts mmap-streamed instead)." -ForegroundColor Yellow
        }
      }
    } catch { # WMI unavailable: skip the guard silently
    }
  }
  $argsList = Build-LlamaArgs $cfg
  $display = if ($cfg.MODEL -eq "bilge") { "Bilge-9B-Talimat" } elseif ($cfg.MODEL -eq "inkling") { "Inkling-2-Mini-Uncensored" } else { "Qwen4-35B-A3B" }

  if ($daemon) {
    Write-Host "Starting $display ($($cfg.QUANT), -ngl $($cfg.NGL), -c $($cfg.CONTEXT))..."
    $proc = Start-Process -FilePath $exe -ArgumentList $argsList -RedirectStandardOutput $LogFile -RedirectStandardError "$LogFile.err" -WindowStyle Hidden -PassThru
    Set-Content -Path $PidFile -Value $proc.Id
    $hhost = Get-HealthHost $cfg
    $hdrs = Get-AuthHeaders $cfg
    Write-Host -NoNewline "Waiting for http://${hhost}:$($cfg.PORT)/health "
    $ready = $false
    for ($w = 0; $w -lt 45; $w++) {
      if ($proc.HasExited) {
        Write-Host ""
        Write-Host "Server exited unexpectedly. Check log: $LogFile.err" -ForegroundColor Red
        exit 1
      }
      try {
        $r = Invoke-WebRequest -Uri "http://${hhost}:$($cfg.PORT)/health" -Headers $hdrs -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
        if ($r.StatusCode -eq 200) { $ready = $true; break }
      } catch {}
      Write-Host -NoNewline "."
      Start-Sleep -Seconds 1
    }
    Write-Host ""
    if (-not $ready) {
      Write-Host "Timed out waiting for server. Check log: $LogFile" -ForegroundColor Red
      exit 1
    }
    Write-Host "Ready! (PID $($proc.Id))" -ForegroundColor Green
    Write-Host "  Web UI:     http://$($cfg.HOST):$($cfg.PORT)"
    Write-Host "  OpenAI API: http://$($cfg.HOST):$($cfg.PORT)/v1"
    Write-Host "  Model ID:   $($cfg.ALIAS)"
    Write-Host "  Log:        $LogFile"
  } else {
    Write-Host "Starting $display in foreground (Ctrl+C to stop)..."
    & $exe @argsList
  }
}

function Cmd-Stop {
  $stopped = $false
  if (Test-Path $TunnelPid) {
    $tp = Get-Content $TunnelPid -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($tp) { Stop-Process -Id ([int]$tp) -Force -ErrorAction SilentlyContinue; $stopped = $true }
    Remove-Item $TunnelPid -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path $PidFile) {
    $p = Get-Content $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) {
      Stop-Process -Id ([int]$p) -Force -ErrorAction SilentlyContinue
      Write-Host "Stopped llama-server (PID $p)."
      $stopped = $true
    }
    Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
  }
  Get-Process -Name "llama-server" -ErrorAction SilentlyContinue | ForEach-Object {
    Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    $stopped = $true
  }
  if (-not $stopped) { Write-Host "qwen4 is not running." }
}

function Cmd-Status {
  $cfg = Load-Config
  $display = if ($cfg.MODEL -eq "inkling") { "Inkling-2-Mini-Uncensored" } else { "Qwen4-35B-A3B" }
  if (Test-ServerRunning) {
    $p = [int](Get-Content $PidFile | Select-Object -First 1)
    $proc = Get-Process -Id $p -ErrorAction SilentlyContinue
    $rssGb = if ($proc) { [Math]::Round($proc.WorkingSet64 / 1GB, 2) } else { 0 }
    $engineBin = if ($cfg.LLAMA_SERVER_BIN) { $cfg.LLAMA_SERVER_BIN } else { "system llama-server" }
    $llmStatus = if ($cfg.LLMTUNING -eq "on") { "ON (3-stage async prefetch/eviction on CPU/partial offload)" } else { "OFF (--no-turbo-async; RAM-resident speed)" }
    Write-Host "Status:      RUNNING (PID $p | RAM ${rssGb} GB)"
    Write-Host "Engine:      $($cfg.ENGINE) ($engineBin)"
    Write-Host "LLMTuning:   $llmStatus"
    Write-Host "Model:       $display ($($cfg.QUANT))"
    Write-Host "Web UI:      http://$($cfg.HOST):$($cfg.PORT)"
    Write-Host "OpenAI API:  http://$($cfg.HOST):$($cfg.PORT)/v1 (model: $($cfg.ALIAS))"
    Write-Host "Config:      -ngl $($cfg.NGL) | -c $($cfg.CONTEXT) | KV $($cfg.KV_TYPE_K)/$($cfg.KV_TYPE_V) | uncensored=$($cfg.UNCENSORED)"
  } else {
    $engineBin = if ($cfg.LLAMA_SERVER_BIN) { $cfg.LLAMA_SERVER_BIN } else { "system llama-server" }
    $llmStatus = if ($cfg.LLMTUNING -eq "on") { "ON (3-stage async prefetch/eviction on CPU/partial offload)" } else { "OFF (--no-turbo-async; RAM-resident speed)" }
    Write-Host "Status:      STOPPED"
    Write-Host "Engine:      $($cfg.ENGINE) ($engineBin)"
    Write-Host "LLMTuning:   $llmStatus"
    Write-Host "Model:       $display ($($cfg.QUANT), alias=$($cfg.ALIAS))"
    Write-Host "Config:      -ngl $($cfg.NGL) | -c $($cfg.CONTEXT) | KV $($cfg.KV_TYPE_K)/$($cfg.KV_TYPE_V) | uncensored=$($cfg.UNCENSORED)"
    Write-Host "Start:       qwen4 start -d"
  }
}

function Select-FastestHfEndpoint([string]$RelPath) {
  if ($env:HF_ENDPOINT) { return $env:HF_ENDPOINT.TrimEnd('/') }
  $cands = @("https://huggingface.co", "https://hf-mirror.com")
  $bestEp = "https://huggingface.co"; $bestSpd = -1.0; $parts = @()
  foreach ($ep in $cands) {
    $res = (& curl.exe -fsSL -r 0-1048575 --connect-timeout 3 --max-time 6 -o NUL -w "%{http_code} %{speed_download}" "$ep/$RelPath" 2>$null)
    $code = "000"; $spd = 0.0
    if ($res -match '^(\d+)\s+([0-9.]+)') { $code = $Matches[1]; $spd = [double]$Matches[2] }
    if ($code -notin @("200", "206")) { $spd = 0.0 }
    $parts += ("{0}: {1:N2} MB/s" -f ($ep -replace '^https://',''), ($spd / 1MB))
    if ($spd -gt $bestSpd) { $bestSpd = $spd; $bestEp = $ep }
  }
  Write-Host ("Auto-selected fastest mirror: $bestEp (" + ($parts -join ", ") + ")")
  return $bestEp
}

function Invoke-FastDownload([string]$Url, [string]$Dest) {
  # aria2c only when explicitly requested ($env:USE_ARIA2="1"); curl progress bar is the default
  $aria = Get-Command aria2c.exe -ErrorAction SilentlyContinue
  if ($env:USE_ARIA2 -eq "1" -and $aria -and (-not (Test-Path $Dest) -or (Test-Path "$Dest.aria2"))) {
    & $aria.Source -c -x 16 -s 16 --min-split-size=4M --file-allocation=none --auto-file-renaming=false --allow-overwrite=true --console-log-level=warn --summary-interval=5 -d (Split-Path $Dest) -o (Split-Path $Dest -Leaf) $Url
    return
  }
  & curl.exe -fL -C - --retry 5 --retry-delay 3 --progress-bar -o $Dest $Url
}

function Cmd-Model($subArgs) {
  $cfg = Load-Config
  $sub = if ($subArgs.Count -gt 0) { $subArgs[0] } else { "list" }
  $subLow = $sub.ToLowerInvariant()
  if ($subLow -notin @("list", "ls", "status", "use", "switch", "select") -and (Normalize-ModelId $subLow)) {
    Cmd-Model (@("use") + $subArgs)
    return
  }
  switch ($subLow) {
    { $_ -in @("list", "ls", "status") } {
      $isAtom = Test-Qwen4AtomicModel $cfg
      $ramGb = Get-TotalRamGb
      $vramGb = Get-TotalVramGb
      $effGb = [Math]::Max($ramGb, $vramGb)
      $diskGb = Get-FreeDiskGb $ModelsRoot
      $q4Def   = if ($ramGb -ge 32) { "UD-IQ4_XS" } elseif ($ramGb -ge 24) { "UD-IQ3_XXS" } else { "UD-IQ2_XXS" }
      $q4AtDef = if ($ramGb -ge 36) { "AD-IQ4_XS" } elseif ($ramGb -ge 32) { "AD-IQ3_S" } elseif ($ramGb -ge 24) { "AD-IQ2_XS" } else { "AD-IQ2_XXS" }
      $inkDef  = if ($ramGb -ge 48) { "AD-Q6_K" } elseif ($ramGb -ge 32) { "AD-Q5_K" } elseif ($ramGb -ge 24) { "AD-IQ4_XS" } else { "AD-IQ2_M" }
      $blgDef  = if ($ramGb -ge 32) { "Q6_K" } elseif ($ramGb -ge 16) { "Q4_K_M" } else { "IQ4_XS" }
      $cmAct   = Get-ModelCatalogMeta $cfg.MODEL
      $display = if ($cmAct) { $cmAct.Display } elseif ($cfg.MODEL -eq "bilge") { "Bilge-9B-Talimat" } elseif ($cfg.MODEL -eq "inkling") { "Inkling-2-Mini-Uncensored" } elseif ($isAtom) { "Qwen4-35B-A3B-AtomicChat" } else { "Qwen4-35B-A3B" }
      Write-Host "Active model: $($cfg.MODEL) ($display)"
      Write-Host "  Quant:      $($cfg.QUANT)"
      Write-Host "  Alias:      $($cfg.ALIAS)"
      Write-Host "  File:       $(Get-ModelPath $cfg)"
      Write-Host "  Uncensored: $($cfg.UNCENSORED) (toggle: qwen4 uncensored on | qwen4 censored)"
      Write-Host ""
      Write-Host "Detected hardware: $ramGb GB RAM | $vramGb GB GPU VRAM | $diskGb GB free disk"
      Write-Host ""
      Write-Host "Category 1 -- Standard Models (16-32 GB RAM -- Full Speed on Consumer PCs/GPUs):"
      Write-Host "  qwen4              Qwen4-35B-A3B (~23 GB, MTP + Heretic-v3 LoRA) $(Get-HwFitBadge 16 16 $effGb)"
      Write-Host "                     Quants: UD-IQ2_XXS, UD-IQ3_XXS, UD-IQ4_XS, Q4_K_M, Q5_K_M, Q6_K, Q8_0 (default: $q4Def)"
      Write-Host "  qwen4-atomic       Qwen4-35B-A3B AtomicChat (~23 GB, baked abliterated) $(Get-HwFitBadge 16 16 $effGb)"
      Write-Host "                     Quants: AD-IQ2_XXS, AD-IQ2_XS, AD-IQ3_S, AD-IQ4_XS, AD-Q4_K_M, AD-Q5_K_M, AD-Q6_K, Q8_0 (default: $q4AtDef)"
      Write-Host "  inkling            Inkling-2-Mini-Uncensored (~8.7 GB, DSpark MTP + Vision) $(Get-HwFitBadge 24 16 $effGb)"
      Write-Host "                     Quants: AD-IQ2_M, AD-IQ2_XXS, AD-IQ2_S, AD-IQ3_XXS, AD-IQ3_S, AD-IQ4_XS, AD-Q4_K, AD-Q5_K, AD-Q6_K, Q8_0 (default: $inkDef)"
      Write-Host "  bilge              Bilge-9B-Talimat (~5.5 GB, Turkce dense chat; 'Built with Bilge') $(Get-HwFitBadge 16 8 $effGb)"
      Write-Host "                     Quants: IQ4_XS, Q4_K_S, Q4_K_M, Q5_K_S, Q5_K_M, Q6_K, Q8_0 (default: $blgDef)"
      foreach ($cid in @("qwen4-29b", "gemma4", "qwen38")) {
        $m = Get-ModelCatalogMeta $cid
        Write-Host ("  {0,-18} {1} (~{2} GB) {3}" -f $cid, $m.Display, $m.EstDisk, (Get-HwFitBadge $m.RecRam $m.MinRam $effGb))
        Write-Host "                     Quants: $($m.Quants) (default: $(Get-DefaultQuantForModel $cid $ramGb))"
      }
      Write-Host ""
      Write-Host "Category 2 -- Workstation / Pro Models (32-128 GB RAM; LLMTuning-capable on smaller RAM):"
      foreach ($cid in @("nemotron", "qwen38-flash")) {
        $m = Get-ModelCatalogMeta $cid
        Write-Host ("  {0,-18} {1} (~{2} GB) {3}" -f $cid, $m.Display, $m.EstDisk, (Get-HwFitBadge $m.RecRam $m.MinRam $effGb))
        Write-Host "                     Quants: $($m.Quants) (default: $(Get-DefaultQuantForModel $cid $ramGb))"
      }
      Write-Host ""
      Write-Host "Category 3 -- Mega / Frontier Models (256-512 GB+ RAM / Multi-GPU Server):"
      foreach ($cid in @("deepseek-v3.2", "glm-5.4", "glm-5.3", "deepseek-v4.1", "kimi-k3")) {
        $m = Get-ModelCatalogMeta $cid
        Write-Host ("  {0,-18} {1} (~{2} GB) {3}" -f $cid, $m.Display, $m.EstDisk, (Get-HwFitBadge $m.RecRam $m.MinRam $effGb))
        Write-Host "                     Quants: $($m.Quants) (default: $(Get-DefaultQuantForModel $cid $ramGb))"
      }
      Write-Host ""
      Write-Host "Switch: qwen4 model <model-id> [QUANT] [--vision] [--force]  ('use' is optional)"
    }
    { $_ -in @("use", "switch", "select") } {
      if ($subArgs.Count -lt 2) { Write-Host "Usage: qwen4 model [use] <model-id> [QUANT] [--vision] [--force]"; exit 1 }
      $rawM = $subArgs[1].ToLowerInvariant()
      $targetM = Normalize-ModelId $rawM
      if (-not $targetM) { throw "Unsupported model: $rawM (run 'qwen4 model list' to see all supported models)" }
      $targetQ = ""; $wantVision = $false; $wantAtomic = ($rawM -match "atomic|uncensored"); $forceHw = $false
      for ($i = 2; $i -lt $subArgs.Count; $i++) {
        if ($subArgs[$i] -eq "--vision") { $wantVision = $true }
        elseif ($subArgs[$i] -eq "--atomic") { $wantAtomic = $true }
        elseif ($subArgs[$i] -in @("--standard", "--censored")) { $wantAtomic = $false }
        elseif ($subArgs[$i] -in @("--force", "-f", "-Force")) { $forceHw = $true }
        elseif ($subArgs[$i] -notlike "-*") { $targetQ = $subArgs[$i] }
      }
      if ($targetM -eq "qwen4" -and -not $wantAtomic) {
        if ($targetQ -like "AD-*" -or $targetQ -eq "Q8_0") { $wantAtomic = $true }
      }
      $ramGb = Get-TotalRamGb
      if ($targetM -eq "bilge") {
        if (-not $targetQ) { $targetQ = if ($ramGb -ge 32) { "Q6_K" } else { "Q4_K_M" } }
        if ($targetQ -notin @("IQ4_XS", "Q4_K_S", "Q4_K_M", "Q5_K_S", "Q5_K_M", "Q6_K", "Q8_0")) { throw "Unsupported QUANT '$targetQ' for Bilge-9B-Talimat. Valid: IQ4_XS, Q4_K_S, Q4_K_M, Q5_K_S, Q5_K_M, Q6_K, Q8_0" }
        $newDir = Join-Path $ModelsRoot "Bilge-9B-Talimat-$BilgeTokenizerKind-$targetQ"
        New-Item -ItemType Directory -Force -Path $newDir | Out-Null
        $fn = "Bilge-9B-Talimat-$BilgeTokenizerKind-$targetQ.gguf"
        $fp = Join-Path $newDir $fn
        $hf = Select-FastestHfEndpoint "$BilgeRepo/resolve/main/$fn"
        Write-Host "Ensuring $fn from $hf..."
        Invoke-FastDownload "$hf/$BilgeRepo/resolve/main/$fn" $fp
        Set-ConfigKv "MODEL" "bilge"
        Set-ConfigKv "QUANT" $targetQ
        Set-ConfigKv "MODEL_DIR" $newDir
        Set-ConfigKv "MODEL_FILE" $fp
        Set-ConfigKv "MMPROJ_FILE" ""
        Set-ConfigKv "DSPARK_FILE" ""
        Set-ConfigKv "PLE_FILE" ""
        Set-ConfigKv "ALIAS" "bilge-9b"
        Set-ConfigKv "MTP" "off"
        Set-ConfigKv "MTP_MAX" "0"
        Set-ConfigKv "LAZY_MODE" "on"
        Set-ConfigKv "UNCENSORED" "off"
        Set-ConfigKv "BATCH_SIZE" "1024"
        Set-ConfigKv "UBATCH_SIZE" "256"
        $curBilgeCtx = 0; [void][int]::TryParse([string]$cfg.CONTEXT, [ref]$curBilgeCtx)
        if ($curBilgeCtx -gt 40960 -or $curBilgeCtx -le 0) {
          Set-ConfigKv "CONTEXT" "40960"
          Sync-PiModelsContext 40960
        }
        if ($cfg.ENGINE -eq "turboquant" -or (Test-TurboKv $cfg)) {
          Set-ConfigKv "KV_TYPE" "f16"
          Set-ConfigKv "KV_TYPE_K" "f16"
          Set-ConfigKv "KV_TYPE_V" "turbo4"
        } else {
          Set-ConfigKv "KV_TYPE" "q8_0"
          Set-ConfigKv "KV_TYPE_K" "q8_0"
          Set-ConfigKv "KV_TYPE_V" "q8_0"
        }
      } elseif ($targetM -eq "inkling") {
        if (-not $targetQ) { $targetQ = if ($ramGb -ge 48) { "AD-Q6_K" } elseif ($ramGb -ge 32) { "AD-Q5_K" } elseif ($ramGb -ge 24) { "AD-IQ4_XS" } else { "AD-IQ2_M" } }
        $newDir = Join-Path $ModelsRoot "Inkling-2-Mini-Uncensored-$targetQ"
        New-Item -ItemType Directory -Force -Path $newDir | Out-Null
        $fn = "Inkling-2-Mini-Uncensored-$targetQ.gguf"
        $fp = Join-Path $newDir $fn
        $hf = Select-FastestHfEndpoint "$InklingRepo/resolve/main/$fn"
        Write-Host "Ensuring $fn from $hf..."
        Invoke-FastDownload "$hf/$InklingRepo/resolve/main/$fn" $fp
        $dsp = Join-Path $newDir $InklingDsparkName
        Write-Host "Ensuring $InklingDsparkName (~0.50 GB DSpark MTP draft head) from $hf..."
        try { Invoke-FastDownload "$hf/$InklingRepo/resolve/main/$InklingDsparkName" $dsp } catch { $dsp = "" }
        $mm = ""
        if ($wantVision) {
          $mq = if ($ramGb -lt 24) { "F16" } else { "BF16" }
          $mn = "mmproj-Inkling-2-Mini-Uncensored-$mq.gguf"
          $mm = Join-Path $newDir $mn
          Write-Host "Ensuring $mn from $hf..."
          Invoke-FastDownload "$hf/$InklingRepo/resolve/main/$mn" $mm
        }
        Set-ConfigKv "MODEL" "inkling"
        Set-ConfigKv "QUANT" $targetQ
        Set-ConfigKv "MODEL_DIR" $newDir
        Set-ConfigKv "MODEL_FILE" $fp
        Set-ConfigKv "MMPROJ_FILE" $mm
        Set-ConfigKv "DSPARK_FILE" $(if ($dsp -and (Test-Path $dsp)) { $dsp } else { "" })
        Set-ConfigKv "PLE_FILE" ""
        Set-ConfigKv "ALIAS" "inkling-2-mini-uncensored"
        Set-ConfigKv "MTP" $(if ($dsp -and (Test-Path $dsp)) { "on" } else { "off" })
        Set-ConfigKv "MTP_MAX" $(if ($dsp -and (Test-Path $dsp)) { "3" } else { "0" })
        Set-ConfigKv "LAZY_MODE" "off"
        Set-ConfigKv "UNCENSORED" "baked"
        if ($ramGb -lt 24) {
          Set-ConfigKv "BATCH_SIZE" "1024"
          Set-ConfigKv "UBATCH_SIZE" "256"
          if ($cfg.ENGINE -eq "turboquant" -or ($cfg.KV_TYPE_K -like "turbo*")) {
            Set-ConfigKv "KV_TYPE" "turbo4"
            Set-ConfigKv "KV_TYPE_K" "turbo4"
            Set-ConfigKv "KV_TYPE_V" "turbo3"
          } else {
            Set-ConfigKv "KV_TYPE_K" "q8_0"
            Set-ConfigKv "KV_TYPE_V" "q4_0"
          }
        }
      } elseif (Get-ModelCatalogMeta $targetM) {
        $cm = Get-ModelCatalogMeta $targetM
        if (-not $targetQ) {
          if (Test-Path $ModelsRoot) {
            $ex = Get-ChildItem -Path $ModelsRoot -Directory -Filter "$($cm.DirPrefix)-*" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($ex) { $targetQ = $ex.Name.Substring($cm.DirPrefix.Length + 1) }
          }
          if (-not $targetQ) { $targetQ = Get-DefaultQuantForModel $targetM $ramGb }
        }
        $newDir = Join-Path $ModelsRoot "$($cm.DirPrefix)-$targetQ"
        $alreadyDl = $false
        if (Test-Path $newDir) {
          $exG = Get-ChildItem -Path $newDir -Filter "*.gguf" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "mmproj-*" -and $_.Name -notlike "dspark-*" } | Select-Object -First 1
          if ($exG) { $alreadyDl = $true }
        }
        $hfInfo = Get-HfQuantFiles $cm.Repo $targetQ
        $exactGb = if ($hfInfo -and $hfInfo.TotalGb -gt 0) { $hfInfo.TotalGb } else { $cm.EstDisk }
        if ($targetM -eq "qwen4-29b") { $exactGb = $exactGb + 12 }
        if (-not $hfInfo -and -not $alreadyDl) {
          Write-Host "Error: Could not resolve GGUF files for '$targetM' quant '$targetQ' in $($cm.Repo)." -ForegroundColor Red
          Write-Host "Supported quants: $($cm.Quants)"
          exit 1
        }
        if (-not (Test-ModelHardwareGuard $cm.Display $targetQ $cm.RecRam $cm.MinRam $exactGb $cm.Category $forceHw $alreadyDl)) { exit 1 }
        New-Item -ItemType Directory -Force -Path $newDir | Out-Null
        $firstFile = ""
        $hf = ""
        if ($hfInfo) {
          $hf = Select-FastestHfEndpoint "$($cm.Repo)/resolve/main/$($hfInfo.Files[0])"
          $totalS = $hfInfo.Files.Count
          Write-Host "Ensuring $($cm.Display) ($targetQ, $totalS shard(s), ~$exactGb GB) from $hf..."
          $si = 1
          foreach ($sf in $hfInfo.Files) {
            $leaf = Split-Path -Leaf $sf
            $dest = Join-Path $newDir $leaf
            Write-Host "  [$si/$totalS] $leaf"
            Invoke-FastDownload "$hf/$($cm.Repo)/resolve/main/$sf" $dest
            if ($si -eq 1) { $firstFile = $dest }
            $si++
          }
        } else {
          $s1 = Get-ChildItem -Path $newDir -Filter "*-00001-of-*.gguf" -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
          if ($s1) { $firstFile = $s1.FullName } else {
            $anyG = Get-ChildItem -Path $newDir -Filter "*.gguf" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "mmproj-*" -and $_.Name -notlike "dspark-*" } | Sort-Object Name | Select-Object -First 1
            if ($anyG) { $firstFile = $anyG.FullName }
          }
        }
        $dsparkPath = ""; $mtpVal = "off"; $mtpMaxVal = "0"; $plePath = ""; $lazyModeVal = "off"
        if ($targetM -eq "qwen4-29b") {
          $egRel = "engram/Qwen4-35B-A3B-engram-IQ4_NL.gguf_file"
          $egDir = Join-Path $newDir "engram"
          New-Item -ItemType Directory -Force -Path $egDir | Out-Null
          $plePath = Join-Path $egDir "Qwen4-35B-A3B-engram-IQ4_NL.gguf_file"
          if (-not $hf) { $hf = Select-FastestHfEndpoint "$($cm.Repo)/resolve/main/$egRel" }
          Write-Host "Ensuring Qwen4 Engram table (--ple Qwen4-35B-A3B-engram-IQ4_NL.gguf_file, 11.5 GB) from $hf..."
          Invoke-FastDownload "$hf/$($cm.Repo)/resolve/main/$egRel" $plePath
          $mtpVal = "on"; $mtpMaxVal = "2"; $lazyModeVal = "on"
        }
        if ($cm.Dspark -and $hf) {
          $dsparkLeaf = Split-Path -Leaf $cm.Dspark
          $dsparkPath = Join-Path $newDir $dsparkLeaf
          Write-Host "Ensuring DSpark MTP draft ($dsparkLeaf) from $hf..."
          try {
            Invoke-FastDownload "$hf/$($cm.Repo)/resolve/main/$($cm.Dspark)" $dsparkPath
            if (Test-Path $dsparkPath) { $mtpVal = "on"; $mtpMaxVal = "3" }
          } catch { $dsparkPath = "" }
        }
        $mmPath = ""
        if ($wantVision -and $cm.Vision -and $hf) {
          $mmLeaf = Split-Path -Leaf $cm.Vision
          $mmPath = Join-Path $newDir $mmLeaf
          Write-Host "Ensuring vision projector ($mmLeaf) from $hf..."
          try { Invoke-FastDownload "$hf/$($cm.Repo)/resolve/main/$($cm.Vision)" $mmPath } catch { $mmPath = "" }
        }
        $effGbNow = [Math]::Max($ramGb, (Get-TotalVramGb))
        $llmVal = if ($effGbNow -gt 0 -and $effGbNow -lt $cm.RecRam) { "on" } else { $cfg.LLMTUNING }
        $kvK = if (Test-TurboKv $cfg) { "turbo4" } else { "q8_0" }
        $kvV = if (Test-TurboKv $cfg) { "turbo3" } else { "q8_0" }
        Set-ConfigKvs ([ordered]@{
          MODEL = $targetM; QUANT = $targetQ; MODEL_DIR = $newDir; MODEL_FILE = $firstFile
          MMPROJ_FILE = $mmPath; DSPARK_FILE = $dsparkPath; PLE_FILE = $plePath; ALIAS = $cm.Alias
          MTP = $mtpVal; MTP_MAX = $mtpMaxVal; LAZY_MODE = $lazyModeVal; UNCENSORED = $cm.Unc
          CONTEXT = $cm.Ctx; KV_TYPE = $kvK; KV_TYPE_K = $kvK; KV_TYPE_V = $kvV
          BATCH_SIZE = "1024"; UBATCH_SIZE = "256"; LLMTUNING = $llmVal
        })
        Sync-PiModelsContext ([int]$cm.Ctx)
        if ($llmVal -eq "on" -and $effGbNow -lt $cm.RecRam) {
          Write-Host "Auto-enabled LLMTuning (LLMTUNING=on) because $($cm.Display) exceeds physical RAM/VRAM." -ForegroundColor Yellow
        }
      } elseif ($wantAtomic) {
        if (-not $targetQ) { $targetQ = if ($ramGb -ge 36) { "AD-IQ4_XS" } elseif ($ramGb -ge 32) { "AD-IQ3_S" } elseif ($ramGb -ge 24) { "AD-IQ2_XS" } else { "AD-IQ2_XXS" } }
        $newDir = Join-Path $ModelsRoot "Qwen4-35B-A3B-Uncensored-$targetQ"
        $loraDir = Join-Path $newDir "lora"
        New-Item -ItemType Directory -Force -Path $newDir, $loraDir | Out-Null
        $s1 = "Qwen4-35B-A3B-Uncensored-$targetQ-00001-of-00002.gguf"
        $hf = Select-FastestHfEndpoint "$Qwen4AtomicRepo/resolve/main/$s1"
        foreach ($idx in @("00001", "00002")) {
          $sn = "Qwen4-35B-A3B-Uncensored-$targetQ-$idx-of-00002.gguf"
          $sp = Join-Path $newDir $sn
          Write-Host "Ensuring $sn from $hf..."
          Invoke-FastDownload "$hf/$Qwen4AtomicRepo/resolve/main/$sn" $sp
        }
        $lazyVal = if ($ramGb -ge 48) { "off" } else { "on" }
        Set-ConfigKvs ([ordered]@{
          MODEL = "qwen4"; QUANT = $targetQ; MODEL_DIR = $newDir; MODEL_FILE = ""; MMPROJ_FILE = ""; PLE_FILE = ""
          ALIAS = "qwen4-35b-a3b"; MTP = "on"; MTP_MAX = "2"; LAZY_MODE = $lazyVal; UNCENSORED = "baked-atomic"
        })
      } else {
        if (-not $targetQ) { $targetQ = if ($ramGb -ge 32) { "UD-IQ4_XS" } elseif ($ramGb -ge 24) { "UD-IQ3_XXS" } else { "UD-IQ2_XXS" } }
        $newDir = Join-Path $ModelsRoot "Qwen4-35B-A3B-$targetQ"
        New-Item -ItemType Directory -Force -Path $newDir | Out-Null
        $hf = Select-FastestHfEndpoint "$Qwen4Repo/resolve/main/$targetQ/Qwen4-35B-A3B-$targetQ-00001-of-00002.gguf"
        foreach ($idx in @("00001", "00002")) {
          $sn = "Qwen4-35B-A3B-$targetQ-$idx-of-00002.gguf"
          $sp = Join-Path $newDir $sn
          Write-Host "Ensuring $sn from $hf..."
          Invoke-FastDownload "$hf/$Qwen4Repo/resolve/main/$targetQ/$sn" $sp
        }
        $lazyVal = if ($ramGb -ge 48) { "off" } else { "on" }
        $uncVal  = if ($cfg.UNCENSORED -eq "on") { "on" } else { "off" }
        Set-ConfigKvs ([ordered]@{
          MODEL = "qwen4"; QUANT = $targetQ; MODEL_DIR = $newDir; MODEL_FILE = ""; MMPROJ_FILE = ""; PLE_FILE = ""
          ALIAS = "qwen4-35b-a3b"; MTP = "on"; MTP_MAX = "2"; LAZY_MODE = $lazyVal; UNCENSORED = $uncVal
        })
      }
      Write-Host "Switched active model to $targetM ($targetQ)." -ForegroundColor Green
      if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
    }
    default {
      Write-Host "Usage: qwen4 model [status|list|<qwen4|qwen4-atomic|inkling|bilge> [QUANT] [--vision]]"
      exit 1
    }
  }
}

function Cmd-Profile($subArgs) {
  $cfg = Load-Config
  $name = if ($subArgs.Count -gt 0) { $subArgs[0].ToLowerInvariant() } else { "status" }
  if ($name -eq "status") {
    Write-Host "Active profile config ($ConfigFile):"
    Write-Host "  Model:      $($cfg.MODEL) ($($cfg.QUANT), alias=$($cfg.ALIAS))"
    $engineBin = if ($cfg.LLAMA_SERVER_BIN) { $cfg.LLAMA_SERVER_BIN } else { "system llama-server" }
    Write-Host "  Engine:     $($cfg.ENGINE) ($engineBin)"
    Write-Host "  Context:    $($cfg.CONTEXT)"
    Write-Host "  GPU layers: -ngl $($cfg.NGL)"
    Write-Host "  KV cache:   K=$($cfg.KV_TYPE_K) / V=$($cfg.KV_TYPE_V)"
    Write-Host "  Batch:      -b $(if ($cfg.BATCH_SIZE) { $cfg.BATCH_SIZE } else { 'default' }) -ub $(if ($cfg.UBATCH_SIZE) { $cfg.UBATCH_SIZE } else { 'default' })"
    if ($cfg.MODEL -eq "qwen4") {
      Write-Host "  MTP:        $($cfg.MTP) (max=$($cfg.MTP_MAX)) | lazy=$($cfg.LAZY_MODE)"
    }
    return
  }

  $isBaked = ($cfg.MODEL -eq "inkling")
  $ramGb = Get-TotalRamGb
  $turboKv = $false
  if ($name -in @("max16", "1m")) {
    $turboKv = Test-TurboKv $cfg
  }
  switch ($name) {
    "desktop"  { $ctx="262144"; $ngl="99"; $mtp="on";  $mmax="3"; $kvk="q8_0"; $kvv="q8_0"; $bs="4096"; $ubs="4096"; $lazy="off" }
    "ultra"    { $ctx="262144"; $ngl="99"; $mtp="on";  $mmax="4"; $kvk="q8_0"; $kvv="q8_0"; $bs="";     $ubs="";     $lazy="off" }
    "max16" {
      if ($cfg.MODEL -eq "bilge") {
        if ($turboKv) { $kvk = "f16"; $kvv = "turbo4" } else { $kvk = "q8_0"; $kvv = "q8_0" }
        $ctx = "40960"
        $ngl="99"; $mtp="off"; $mmax="0"; $bs="1024"; $ubs="256"; $lazy="on"
      } else {
        if ($turboKv) {
          $kvk = "turbo4"; $kvv = "turbo3"
          $ctx = [string](Get-RecommendedTurboContext $cfg)
        } else {
          $kvk = "q4_0"; $kvv = "q4_0"
          if ($cfg.MODEL -eq "inkling") { $ctx = "196608" }
          else { $ctx = "131072" }
        }
        $ngl="99"; $mtp="on"; $mmax="2"; $bs="1024"; $ubs="256"; $lazy="on"
      }
    }
    "1m" {
      if ($turboKv) { $kvk = "turbo4"; $kvv = "turbo3" } else { $kvk = "q4_0"; $kvv = "q4_0" }
      $ctx="1048576"; $ngl="99"; $mtp="on"; $mmax="2"; $bs="1024"; $ubs="256"; $lazy="on"
      $slot = (Join-Path $ConfDir "slots")
      New-Item -ItemType Directory -Force -Path $slot | Out-Null
      if ($ramGb -gt 0 -and $ramGb -lt 24) {
        Write-Host "Warning: detected $ramGb GB RAM (< 24 GB). A 1M-token KV cache needs ~24+ GB free even with quantized KV (turbo4/turbo3 or q4_0); llama-server will OOM or swap hard during prefill." -ForegroundColor Yellow
        Write-Host "         1M context is only safe on 24-64 GB+ machines." -ForegroundColor Yellow
      }
    }
    "cool"     { $ctx="131072"; $ngl="99"; $mtp="on";  $mmax="2"; $kvk="q8_0"; $kvv="q4_0"; $bs="1024"; $ubs="256";  $lazy="on"  }
    "turbo"    { $ctx="81920";  $ngl="99"; $mtp="on";  $mmax="3"; $kvk="q8_0"; $kvv="q8_0"; $bs="";     $ubs="";     $lazy="on"  }
    "balanced" { $ctx="40960";  $ngl="99"; $mtp="on";  $mmax="2"; $kvk="q4_0"; $kvv="q4_0"; $bs="";     $ubs="";     $lazy="on"  }
    "lite"     { $ctx="24576";  $ngl="35"; $mtp="on";  $mmax="2"; $kvk="q4_0"; $kvv="q4_0"; $bs="";     $ubs="";     $lazy="on"  }
    "eco"      { $ctx="8192";   $ngl="30"; $mtp="off"; $mmax="0"; $kvk="q4_0"; $kvv="q4_0"; $bs="";     $ubs="";     $lazy="on"  }
    default {
      Write-Host "Usage: qwen4 profile [status|desktop|ultra|max16|1m|cool|turbo|balanced|lite|eco]"
      Write-Host "  desktop   256K ctx (262144), k8v8, -b/-ub 4096, RAM-resident"
      Write-Host "  ultra     256K ctx (262144), k8v8, RAM-resident"
      Write-Host "  max16     16 GB machines: max safe ctx w/o OOM (turbo4/turbo3 KV w/ TurboQuant+ engine, else q4_0)"
      Write-Host "  1m        1M ctx (1048576) for 24-64 GB+ machines, turbo4/turbo3 KV (else q4_0)"
      Write-Host "  cool      128K ctx (131072), k8v4, -b 1024 -ub 256"
      Write-Host "  turbo      80K ctx (81920),  q8_0 (k8v4 on 16GB inkling) [default]"
      Write-Host "  balanced   40K ctx (40960),  q4_0"
      Write-Host "  lite       24K ctx (24576),  q4_0, -ngl 35"
      Write-Host "  eco         8K ctx (8192),   q4_0, -ngl 30"
      exit 1
    }
  }

  if ($isBaked) {
    if ($name -eq "eco" -or -not ($cfg.DSPARK_FILE -and (Test-Path $cfg.DSPARK_FILE))) {
      $mtp = "off"; $mmax = "0"
    } else {
      $mtp = "on"; $mmax = "3"
    }
    $lazy = "off"
    if ($ramGb -lt 24) {
      $bs = "1024"; $ubs = "256"
      if ($name -eq "turbo") { $kvk = "q8_0"; $kvv = "q4_0" }
    }
  }

  $slotVal = if ($name -eq "1m") { $slot } else { "" }
  Set-ConfigKvs ([ordered]@{
    CONTEXT = $ctx; NGL = $ngl; MTP = $mtp; MTP_MAX = $mmax; LAZY_MODE = $lazy
    KV_TYPE = $kvk; KV_TYPE_K = $kvk; KV_TYPE_V = $kvv
    BATCH_SIZE = $bs; UBATCH_SIZE = $ubs; SLOT_SAVE_PATH = $slotVal
  })
  Sync-PiModelsContext ([int]$ctx)
  Write-Host "Profile '$name' saved: -c $ctx, -ngl $ngl, KV=$kvk/$kvv, batch=$(if($bs){$bs}else{'default'})/$(if($ubs){$ubs}else{'default'})$(if ($name -eq '1m') { ', slot-save=' + $slot })" -ForegroundColor Green
  if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
}

function Get-EngineTurboFlags($bin) {
  $help = Get-LlamaHelpText $bin
  $kIdx = -1
  for ($i = 0; $i -lt $help.Count; $i++) {
    if ($help[$i] -match "--cache-type-k") { $kIdx = $i; break }
  }
  if ($kIdx -lt 0) { return "none" }
  $window = $help[([Math]::Max(0, $kIdx))..([Math]::Min($help.Count - 1, $kIdx + 4))] -join "`n"
  if ($window -match "turbo4" -or $window -match "turbo3") { return "turbo4 turbo3" }
  if ($window -match "turbo2") { return "turbo2" }
  return "none"
}

function Get-WindowsTurboQuantBackend {
  if ($env:TURBOQUANT_BACKEND) {
    $ov = $env:TURBOQUANT_BACKEND.Trim().ToLowerInvariant()
    if ($ov -in @("cuda", "cpu")) { return $ov }
  }
  $nvSmi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
  if ($nvSmi) {
    try {
      $nvOut = (& nvidia-smi -L 2>$null)
      if ($LASTEXITCODE -eq 0 -and $nvOut) { return "cuda" }
    } catch {}
  }
  return "cpu"
}

function Get-WindowsTurboQuantAssetName {
  if ((Get-WindowsTurboQuantBackend) -eq "cuda") {
    return "turboquant-llama-windows-x64-cuda.zip"
  }
  return "turboquant-llama-windows-x64.zip"
}

function Get-LatestTurboQuantReleaseInfo {
  $repo = if ($env:TURBOQUANT_GH_REPO) { $env:TURBOQUANT_GH_REPO } else { "alicangnll/turboquant_plus" }
  $backend = Get-WindowsTurboQuantBackend
  $preferredAsset = Get-WindowsTurboQuantAssetName
  $fallbackAsset = "turboquant-llama-windows-x64.zip"
  try {
    $rels = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases?per_page=10" -Headers @{ "User-Agent" = "qwen4-mac" } -ErrorAction Stop
    $candidates = if ($preferredAsset -ne $fallbackAsset) { @($preferredAsset, $fallbackAsset) } else { @($preferredAsset) }
    foreach ($want in $candidates) {
      foreach ($r in $rels) {
        foreach ($a in $r.assets) {
          if ($a.name -eq $want -and $a.browser_download_url) {
            $matchedBackend = if ($want -eq "turboquant-llama-windows-x64-cuda.zip") { "cuda" } else { "cpu" }
            $isFallback = ($backend -eq "cuda" -and $want -ne $preferredAsset)
            return @{
              Tag = [string]$r.tag_name
              Updated = [string]$a.updated_at
              Url = [string]$a.browser_download_url
              Asset = $want
              Repo = $repo
              Backend = $matchedBackend
              FallbackFromCuda = $isFallback
            }
          }
        }
      }
    }
  } catch {}
  return $null
}

function Install-TurboQuantRelease {
  $targetDir = Join-Path $env:USERPROFILE ".local\lib\turboquant"
  $info = Get-LatestTurboQuantReleaseInfo
  if (-not $info) { return $null }
  if ($info.FallbackFromCuda) {
    Write-Host "Note: turboquant-llama-windows-x64-cuda.zip not yet published; falling back to $($info.Asset)." -ForegroundColor Yellow
  }
  Write-Host "Downloading $($info.Asset) ($($info.Tag), $($info.Backend))..."
  try {
    # A running llama-server locks its .exe on Windows -- stop it before overwrite.
    Get-Process -Name "llama-server" -ErrorAction SilentlyContinue | ForEach-Object {
      try { Stop-Process -Id $_.Id -Force -ErrorAction Stop; Write-Host "Stopped running llama-server (PID $($_.Id))" } catch {}
    }
    $tmp = Join-Path $env:TEMP ("tq-rel-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $zipPath = Join-Path $tmp $info.Asset
    & curl.exe -fL --retry 4 --retry-delay 2 --progress-bar -o $zipPath $info.Url
    if ($LASTEXITCODE -ne 0) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue; return $null }
    Expand-Archive -Path $zipPath -DestinationPath $tmp -Force
    $foundExe = Get-ChildItem -Path $tmp -Recurse -Filter "llama-server.exe" | Select-Object -First 1
    if (-not $foundExe) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue; return $null }
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    # Remove stale backend DLLs (e.g., ggml-cuda.dll when switching CUDA <-> CPU) before copy
    Get-ChildItem -Path $targetDir -Filter "*.dll" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    try {
      Get-ChildItem -Path $foundExe.DirectoryName | Copy-Item -Destination $targetDir -Recurse -Force -ErrorAction Stop
    } catch {
      # Locked exe: move the old one aside and retry
      $oldExe = Join-Path $targetDir "llama-server.exe.old"
      try { Move-Item -Force (Join-Path $targetDir "llama-server.exe") $oldExe -ErrorAction Stop } catch {}
      Remove-Item -Force $oldExe -ErrorAction SilentlyContinue
      Get-ChildItem -Path $foundExe.DirectoryName | Copy-Item -Destination $targetDir -Recurse -Force
    }
    "$($info.Tag)|$($info.Updated)|$($info.Asset)" | Set-Content -Path (Join-Path $targetDir ".release_stamp") -Encoding UTF8
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    $exeOut = Join-Path $targetDir "llama-server.exe"
    if (Test-Path $exeOut) {
      Write-Host "Installed TurboQuant+ release ($($info.Tag), $($info.Backend)) to $exeOut" -ForegroundColor Green
      return $exeOut
    }
  } catch {}
  return $null
}

function Cmd-Upgrade($subArgs) {
  $doCli = $true; $doEng = $true; $checkOnly = $false; $force = $false; $useMain = $false
  foreach ($a in $subArgs) {
    switch ($a) {
      "--cli"    { $doCli = $true; $doEng = $false }
      "--engine" { $doCli = $false; $doEng = $true }
      "--check"  { $checkOnly = $true }
      "--force"  { $force = $true }
      "-f"       { $force = $true }
      "--main"   { $useMain = $true }
      default    { Write-Host "Usage: qwen4 upgrade [--check] [--cli] [--engine] [--force] [--main]"; return }
    }
  }
  $cliRepo = if ($env:QWEN4_GH_REPO) { $env:QWEN4_GH_REPO } else { "alicangnll/qwen4-mac" }
  $latestTag = ""
  if ($doCli) {
    if ($useMain) { $latestTag = "main" }
    else {
      $cands = @()
      try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$cliRepo/releases/latest" -Headers @{ "User-Agent" = "qwen4-mac" } -ErrorAction Stop
        if ($rel.tag_name) { $cands += [string]$rel.tag_name }
      } catch {}
      try {
        $tags = Invoke-RestMethod -Uri "https://api.github.com/repos/$cliRepo/tags?per_page=20" -Headers @{ "User-Agent" = "qwen4-mac" } -ErrorAction Stop
        foreach ($t in $tags) { if ($t.name -match '^v?\d+\.\d+') { $cands += [string]$t.name } }
      } catch {}
      $bestVer = [version]"0.0.0"
      foreach ($c in $cands) {
        try {
          $v = [version](($c -replace '^v','') -replace '[^0-9.].*$','')
          if ($v -ge $bestVer) { $bestVer = $v; $latestTag = $c }
        } catch {}
      }
    }
  }
  $tqInfo = if ($doEng) { Get-LatestTurboQuantReleaseInfo } else { $null }
  $stampFile = Join-Path $env:USERPROFILE ".local\lib\turboquant\.release_stamp"
  $curStamp = if (Test-Path $stampFile) { (Get-Content $stampFile -Raw).Trim() } else { "" }

  if ($checkOnly) {
    Write-Host "qwen4 CLI:        installed=$Qwen4Version | latest=$(if($latestTag){$latestTag}else{'unknown'}) ($PSCommandPath)"
    Write-Host "TurboQuant+ eng:  installed=$(if($curStamp){$curStamp}else{'untracked'}) | latest=$(if($tqInfo){"$($tqInfo.Tag) [$($tqInfo.Asset)] ($($tqInfo.Updated))"}else{'unknown'})"
    return
  }

  $wasRunning = Test-ServerRunning
  $changed = $false
  $cfg = Load-Config

  if ($doCli) {
    $ref = if ($latestTag) { $latestTag } else { "main" }
    $latestVer = $ref -replace '^v',''
    $isUpToDate = $false
    if (-not $useMain -and $latestVer -match '^\d+\.\d+') {
      try { $isUpToDate = ([version]$Qwen4Version -ge [version]($latestVer -replace '[^0-9.].*$','')) } catch { $isUpToDate = ($latestVer -eq $Qwen4Version) }
    }
    if (-not $force -and -not $useMain -and $isUpToDate) {
      Write-Host "qwen4 CLI is already up to date (v$Qwen4Version, latest=$ref)."
    } else {
      $url = "https://raw.githubusercontent.com/$cliRepo/$ref/qwen4.ps1"
      $tmp = Join-Path $env:TEMP ("qwen4-upgrade-" + [guid]::NewGuid().ToString("N") + ".ps1")
      Write-Host "Downloading qwen4.ps1 ($ref)..."
      & curl.exe -fsSL --retry 3 --retry-delay 2 -o $tmp $url
      if ($LASTEXITCODE -ne 0) { Remove-Item -Force $tmp -ErrorAction SilentlyContinue; Write-Host "Error: failed to download qwen4.ps1." -ForegroundColor Red; exit 1 }
      $tokens = $null; $errs = $null
      [void][System.Management.Automation.Language.Parser]::ParseFile($tmp, [ref]$tokens, [ref]$errs)
      if ($errs -and $errs.Count -gt 0) { Remove-Item -Force $tmp -ErrorAction SilentlyContinue; Write-Host "Error: downloaded qwen4.ps1 failed syntax check." -ForegroundColor Red; exit 1 }
      Copy-Item -Force $tmp $PSCommandPath
      Remove-Item -Force $tmp -ErrorAction SilentlyContinue
      Write-Host "Upgraded qwen4 CLI -> $ref ($PSCommandPath)" -ForegroundColor Green
      # The running process still holds the OLD function definitions. Re-exec
      # the freshly written script for the engine part so fixes in it apply.
      if ($doEng -and -not $env:QWEN4_UPGRADE_REEXEC) {
        Write-Host "Handing off to the upgraded CLI for the engine step..."
        $env:QWEN4_UPGRADE_REEXEC = "1"
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath upgrade $subArgs
        return
      }
      $changed = $true
    }
  }

  if ($doEng) {
    if ($cfg.ENGINE -ne "turboquant" -and -not $force) {
      Write-Host "Engine is '$($cfg.ENGINE)' (not turboquant) -- skipping TurboQuant+ download (use --engine --force to install)."
    } elseif (-not $tqInfo) {
      Write-Host "Warning: no Windows TurboQuant+ release asset found." -ForegroundColor Yellow
    } else {
      $latestStamp = "$($tqInfo.Tag)|$($tqInfo.Updated)|$($tqInfo.Asset)"
      $exePath = Join-Path $env:USERPROFILE ".local\lib\turboquant\llama-server.exe"
      if (-not $force -and (Test-Path $exePath) -and $curStamp -eq $latestStamp) {
        Write-Host "TurboQuant+ engine is already up to date ($($tqInfo.Tag), $($tqInfo.Asset), $($tqInfo.Updated))."
      } else {
        $installed = Install-TurboQuantRelease
        if ($installed) {
          Set-ConfigKv "ENGINE" "turboquant"
          Set-ConfigKv "LLAMA_SERVER_BIN" $installed
          $changed = $true
        } else {
          Write-Host "Error: failed to install TurboQuant+ release." -ForegroundColor Red; exit 1
        }
      }
    }
  }

  if ($changed -and $wasRunning) {
    Write-Host "Restarting qwen4 server to apply upgrade..."
    Cmd-Stop
    Cmd-Start @("-d")
  } elseif (-not $changed) {
    Write-Host "Everything is already up to date."
  }
}

function Sync-PiModelsContext([int]$NewCtx) {
  if ($NewCtx -lt 2048) { return }
  $piFile = Join-Path $env:USERPROFILE ".pi\agent\models.json"
  if (-not (Test-Path $piFile)) { return }
  try {
    $cfg = Load-Config
    $alias = if ($cfg.ALIAS) { $cfg.ALIAS } else { "qwen4-35b-a3b" }
    $data = Get-Content -Path $piFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $changed = $false
    if ($data.providers) {
      foreach ($prop in $data.providers.PSObject.Properties) {
        $prov = $prop.Value
        if ($prov.models) {
          foreach ($m in $prov.models) {
            if ($m.id -eq $alias) {
              $m.contextWindow = $NewCtx
              $changed = $true
            }
          }
        }
      }
    }
    if ($changed) {
      $data | ConvertTo-Json -Depth 12 | Set-Content -Path $piFile -Encoding UTF8
    }
  } catch {}
}

function Parse-ContextValue([string]$Raw) {
  $low = $Raw.Trim().ToLowerInvariant()
  switch ($low) {
    "8k"   { return 8192 }
    "16k"  { return 16384 }
    "24k"  { return 24576 }
    "32k"  { return 32768 }
    "40k"  { return 40960 }
    "64k"  { return 65536 }
    "80k"  { return 81920 }
    "96k"  { return 98304 }
    "128k" { return 131072 }
    "160k" { return 163840 }
    "196k" { return 196608 }
    "256k" { return 262144 }
    "512k" { return 524288 }
    "1m"   { return 1048576 }
  }
  if ($low -match '^(\d+)k$') { return ([int]$Matches[1]) * 1024 }
  if ($low -match '^(\d+)m$') { return ([int]$Matches[1]) * 1048576 }
  if ($low -match '^\d+$')    { return [int]$low }
  return 0
}

function Cmd-Context($subArgs) {
  $cfg = Load-Config
  $arg = if ($subArgs.Count -gt 0) { $subArgs[0] } else { "status" }
  if ($arg -eq "status") {
    Write-Host "Context:     $($cfg.CONTEXT)"
    Write-Host "KV Cache:    $($cfg.KV_TYPE_K)/$($cfg.KV_TYPE_V)"
    Write-Host "Uncensored:  $($cfg.UNCENSORED)"
    Write-Host "Change with: qwen4 context <N|64k|80k|128k|160k|196k|256k|512k|1m>"
    return
  }
  $newCtx = Parse-ContextValue $arg
  if ($newCtx -lt 2048 -or $newCtx -gt 1048576) {
    Write-Host "Error: invalid context '$arg'. Use 2048..1048576 or shorthand (e.g. 64k, 128k, 160k, 196k, 256k, 512k, 1m)." -ForegroundColor Red
    exit 1
  }
  $ramGb = Get-TotalRamGb
  $isAtom = Test-Qwen4AtomicModel $cfg
  if ($cfg.MODEL -eq "qwen4" -and -not $isAtom -and $ramGb -gt 0 -and $ramGb -lt 24 -and $cfg.UNCENSORED -eq "on" -and $newCtx -gt 163840) {
    Write-Host "Warning: 16 GB RAM + Heretic-v3 LoRA at -c $newCtx (>160K) may reduce speed due to page-cache pressure (160K recommended)." -ForegroundColor Yellow
  } elseif ($ramGb -gt 0 -and $ramGb -lt 24 -and $newCtx -gt 262144) {
    Write-Host "Warning: -c $newCtx on $ramGb GB RAM may OOM or swap heavily during prefill." -ForegroundColor Yellow
  }
  Set-ConfigKv "CONTEXT" ([string]$newCtx)
  Sync-PiModelsContext $newCtx
  Write-Host "Context saved: -c $newCtx (synced Pi models.json if present)."
  if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
}

function Cmd-Kv($subArgs) {
  $cfg = Load-Config
  $a1 = if ($subArgs.Count -gt 0) { $subArgs[0] } else { "status" }
  $a2 = if ($subArgs.Count -gt 1) { $subArgs[1] } else { "" }
  if ($a1 -eq "status") {
    $bin = Get-LlamaBin $cfg
    Write-Host "KV Cache:    K=$($cfg.KV_TYPE_K) / V=$($cfg.KV_TYPE_V)"
    Write-Host "Engine:      $($cfg.ENGINE) ($bin)"
    Write-Host "Turbo KV:    $(Get-EngineTurboFlags $bin)"
    Write-Host "Change with: qwen4 kv <turbo4/turbo3 | turbo4/turbo2 | k8v4 | q8_0 | q4_0 | f16>"
    return
  }
  $low = $a1.ToLowerInvariant()
  if ($low -eq "k8v4") { $k = "q8_0"; $v = "q4_0" }
  elseif ($low -eq "k8v8") { $k = "q8_0"; $v = "q8_0" }
  elseif ($low -eq "k4v4") { $k = "q4_0"; $v = "q4_0" }
  elseif ($low -like "*/*") { $parts = $low.Split("/", 2); $k = $parts[0]; $v = $parts[1] }
  else { $k = $low; $v = if ($a2) { $a2.ToLowerInvariant() } else { $low } }
  $valid = @("f16","bf16","q8_0","q4_0","q4_1","q5_0","q5_1","turbo2","turbo3","turbo4")
  if ($k -notin $valid -or $v -notin $valid) {
    Write-Host "Error: invalid KV type '$k/$v'. Valid: $($valid -join ', ')" -ForegroundColor Red
    exit 1
  }
  if (($k -like "turbo*" -or $v -like "turbo*") -and -not (Test-TurboKv $cfg)) {
    Write-Host "Error: active llama-server does not support $k/$v. Run 'qwen4 engine turboquant' first." -ForegroundColor Red
    exit 1
  }
  Set-ConfigKvs ([ordered]@{ KV_TYPE = $k; KV_TYPE_K = $k; KV_TYPE_V = $v })
  Write-Host "KV cache saved: K=$k / V=$v."
  if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
}

function Cmd-LLMTuning($subArgs) {
  $cfg = Load-Config
  $mode = if ($subArgs.Count -gt 0) { $subArgs[0].ToLowerInvariant() } else { "status" }
  switch ($mode) {
    "status" {
      $st = if ($cfg.LLMTUNING -eq "on") { "ON (--turbo-async; auto-skipped when all layers are on GPU)" } else { "OFF (--no-turbo-async; RAM-resident speed)" }
      Write-Host "LLMTuning:   $st"
    }
    "on" {
      Set-ConfigKv "LLMTUNING" "on"
      Write-Host "LLMTuning enabled (LLMTUNING=on)."
      if (Test-ServerRunning) { Write-Host "Restart to apply: qwen4 stop && qwen4 start -d" }
    }
    "off" {
      Set-ConfigKv "LLMTUNING" "off"
      Write-Host "LLMTuning disabled (LLMTUNING=off; passes --no-turbo-async)."
      if (Test-ServerRunning) { Write-Host "Restart to apply: qwen4 stop && qwen4 start -d" }
    }
    default { Write-Host "Usage: qwen4 llmtuning [status|on|off]"; exit 1 }
  }
}

function Cmd-Engine($subArgs) {
  $cfg = Load-Config
  $mode = if ($subArgs.Count -gt 0) { $subArgs[0] } else { "status" }
  $flag = if ($subArgs.Count -gt 1) { $subArgs[1] } else { "" }
  switch ($mode) {
    "status" {
      $bin = Get-LlamaBin $cfg
      $binDir = Split-Path -Parent $bin
      $winBackend = if (Test-Path (Join-Path $binDir "ggml-cuda.dll")) { "cuda" } else { "cpu" }
      Write-Host "Engine:      $($cfg.ENGINE)"
      Write-Host "Binary:      $bin"
      Write-Host "Backend:     $winBackend (detected: $(Get-WindowsTurboQuantBackend))"
      $ver = (& $bin --version 2>$null | Select-Object -First 1)
      if (-not $ver) { $ver = "?" }
      Write-Host "Version:     $ver"
      Write-Host "Turbo KV:    $(Get-EngineTurboFlags $bin)"
    }
    "default" {
      Set-ConfigKv "ENGINE" "default"
      Set-ConfigKv "LLAMA_SERVER_BIN" ""
      Write-Host "Engine set to default (system llama-server on PATH)."
      if (Test-ServerRunning) { Write-Host "Restart to apply: qwen4 stop && qwen4 start -d" }
    }
    "turboquant" {
      $candidates = @(
        (Join-Path $env:USERPROFILE ".local\lib\turboquant\llama-server.exe"),
        (Join-Path $env:LOCALAPPDATA "qwen4-mac\llama.cpp-turboquant\llama-server.exe"),
        (Join-Path $env:USERPROFILE "Documents\GitHub\TurboTuning\llama-cpp-turboquant\build\bin\llama-server.exe"),
        (Join-Path $env:USERPROFILE "Documents\GitHub\turboquant_plus\llama-cpp-turboquant\build\bin\llama-server.exe")
      )
      $found = $null
      if ($flag -ne "--update" -and $flag -ne "-Update") {
        $found = $candidates | Where-Object { (Test-Path $_) } | Select-Object -First 1
      }
      if (-not $found) {
        $found = Install-TurboQuantRelease
      }
      if ($found) {
        Set-ConfigKv "ENGINE" "turboquant"
        Set-ConfigKv "LLAMA_SERVER_BIN" $found
        $tqFlags = Get-EngineTurboFlags $found
        Write-Host "TurboQuant+ engine saved: $found"
        Write-Host "Turbo KV flags: $tqFlags"
        if ($tqFlags -match "turbo4") {
          $isBaked = ($cfg.MODEL -eq "inkling")
          $isBilge = ($cfg.MODEL -eq "bilge")
          $tqCtx = Get-RecommendedTurboContext $cfg
          $curCtx = 0; [void][int]::TryParse([string]$cfg.CONTEXT, [ref]$curCtx)
          if ($isBilge) {
            if ($curCtx -gt 40960 -or ($cfg.KV_TYPE_V -notlike "turbo*")) {
              Set-ConfigKvs ([ordered]@{
                CONTEXT = [string]$tqCtx; KV_TYPE = "f16"; KV_TYPE_K = "f16"; KV_TYPE_V = "turbo4"
                BATCH_SIZE = "1024"; UBATCH_SIZE = "256"; CACHE_REUSE = "256"
              })
              Sync-PiModelsContext $tqCtx
              Write-Host "TurboQuant+ context & KV configured (Bilge-9B dense): -c $tqCtx, KV=f16/turbo4, batch=1024/256, cache-reuse=256"
            }
          } elseif ($curCtx -le 81920 -or ($cfg.KV_TYPE_K -notlike "turbo*") -or ($tqCtx -eq 163840 -and $curCtx -gt 163840)) {
            $tqRam = Get-TotalRamGb
            $tqB = if ($isBaked -or ($tqRam -gt 0 -and $tqRam -lt 24)) { "1024" } else { "2048" }
            $tqUb = if ($isBaked -or ($tqRam -gt 0 -and $tqRam -lt 24)) { "256" } else { "512" }
            Set-ConfigKvs ([ordered]@{
              CONTEXT = [string]$tqCtx; KV_TYPE = "turbo4"; KV_TYPE_K = "turbo4"; KV_TYPE_V = "turbo3"
              BATCH_SIZE = $tqB; UBATCH_SIZE = $tqUb; CACHE_REUSE = "256"
            })
            Sync-PiModelsContext $tqCtx
            Write-Host "TurboQuant+ context & KV configured: -c $tqCtx, KV=turbo4/turbo3, batch=$tqB/$tqUb, cache-reuse=256"
          }
        }
        if (Test-ServerRunning) { Write-Host "Restart to apply: qwen4 stop && qwen4 start -d" }
      } else {
        Write-Host "Error: TurboQuant+ llama-server.exe not found locally and no Windows release asset is published yet." -ForegroundColor Red
        foreach ($c in $candidates) { Write-Host "  - $c" }
        Write-Host ""
        Write-Host "Build it with:"
        Write-Host '  git clone https://github.com/alicangnll/turboquant_plus.git "$env:USERPROFILE\Documents\GitHub\turboquant_plus"'
        Write-Host '  cd "$env:USERPROFILE\Documents\GitHub\turboquant_plus\llama-cpp-turboquant"'
        Write-Host '  cmake -B build -DGGML_CUDA=ON && cmake --build build --config Release --target llama-server -j'
        exit 1
      }
    }
    default {
      $p = $mode
      if (-not (Test-Path $p) -or (Get-Item $p).PSIsContainer) {
        Write-Host "Error: not an executable file: $p" -ForegroundColor Red
        Write-Host "Usage: qwen4 engine [status | default | turboquant | <path-to-llama-server>]"
        exit 1
      }
      Set-ConfigKv "ENGINE" "custom"
      Set-ConfigKv "LLAMA_SERVER_BIN" $p
      Write-Host "Custom engine saved: $p"
      Write-Host "Turbo KV flags: $(Get-EngineTurboFlags $p)"
      if (Test-ServerRunning) { Write-Host "Restart to apply: qwen4 stop && qwen4 start -d" }
    }
  }
}

function Cmd-Censored($subArgs) {
  $cfg = Load-Config
  $sub = if ($subArgs.Count -gt 0) { $subArgs[0].ToLowerInvariant() } else { "on" }
  if ($sub -eq "status") { Cmd-Uncensored @("status"); return }
  $isAtom = Test-Qwen4AtomicModel $cfg
  if ($isAtom) {
    Write-Host "Switching from AtomicChat abliterated model to standard censored Unsloth Qwen4..."
    Set-ConfigKv "UNCENSORED" "off"
    Cmd-Model @("use", "qwen4", "--standard")
  } else {
    Cmd-Uncensored @("off")
  }
}

function Cmd-Uncensored($subArgs) {
  $cfg = Load-Config
  if ($cfg.MODEL -eq "inkling" -or $cfg.MODEL -eq "glm-5.4") {
    Write-Host "$($cfg.MODEL) already has refusal-direction ablation baked in."
    return
  }
  $isAtom = Test-Qwen4AtomicModel $cfg
  $mode = if ($subArgs.Count -gt 0) { $subArgs[0].ToLowerInvariant() } else { "status" }
  if ($isAtom) {
    if ($mode -eq "off") { Cmd-Censored @("on") }
    else { Write-Host "UNCENSORED=ON (baked-in AtomicChat $($cfg.QUANT); switch to censored: qwen4 censored)" }
    return
  }
  if ($cfg.MODEL -ne "qwen4" -and $cfg.MODEL -ne "nemotron") {
    Write-Host "Uncensored LoRA toggle is supported for 'qwen4' (Heretic-v3 LoRA) and 'nemotron' (Hierophant LoRA)."
    Write-Host "Active model '$($cfg.MODEL)' does not have an auto-configured uncensored LoRA."
    return
  }
  $loraLbl = if ($cfg.MODEL -eq "nemotron") { (Get-NemotronLoraSpec $cfg.QUANT).Label } else { "Heretic-v3 LoRA" }
  switch ($mode) {
    "on"  {
      if ($cfg.MODEL -eq "nemotron") { [void](Ensure-NemotronLora $cfg) }
      Set-ConfigKv "UNCENSORED" "on"
      $ramGb = Get-TotalRamGb
      $curCtx = 0; [void][int]::TryParse([string]$cfg.CONTEXT, [ref]$curCtx)
      if ($cfg.MODEL -eq "qwen4" -and $ramGb -gt 0 -and $ramGb -lt 24 -and $curCtx -gt 163840 -and ($cfg.KV_TYPE_K -like "turbo*")) {
        Set-ConfigKv "CONTEXT" "163840"
        Sync-PiModelsContext 163840
        Write-Host "Adjusted 16 GB TurboQuant+ context to 163840 (160K) for Heretic-v3 LoRA."
      }
      Write-Host "UNCENSORED=on saved ($loraLbl)."
      if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
    }
    "off" {
      Set-ConfigKv "UNCENSORED" "off"
      Write-Host "Censored mode saved (UNCENSORED=off, standard Unsloth weights)."
      if (Test-ServerRunning) { Cmd-Stop; Cmd-Start @("-d") }
    }
    default { Write-Host "UNCENSORED=$($cfg.UNCENSORED) ($loraLbl -- toggle: qwen4 uncensored on | qwen4 censored)" }
  }
}

function Cmd-Auth($subArgs) {
  $cfg = Load-Config
  $mode = if ($subArgs.Count -gt 0) { $subArgs[0] } else { "status" }
  switch ($mode) {
    "show" {
      if ($cfg.AUTH_USER -and $cfg.AUTH_PASS) {
        Write-Host "Username:   $($cfg.AUTH_USER)"
        Write-Host "Password:   $($cfg.AUTH_PASS)"
        Write-Host "OpenAI Key: $($cfg.AUTH_USER):$($cfg.AUTH_PASS)"
      } else { Write-Host "Auth: DISABLED" }
    }
    "off" { Set-ConfigKv "AUTH_USER" ""; Set-ConfigKv "AUTH_PASS" ""; Write-Host "Auth disabled." }
    "random" {
      $u = if ($subArgs.Count -gt 1) { $subArgs[1] } elseif ($cfg.AUTH_USER) { $cfg.AUTH_USER } else { "admin" }
      $b = New-Object byte[] 18
      [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
      $p = [Convert]::ToBase64String($b).Replace('+','-').Replace('/','_').TrimEnd('=')
      Set-ConfigKv "AUTH_USER" $u; Set-ConfigKv "AUTH_PASS" $p
      Write-Host "OpenAI Key: ${u}:${p}"
    }
    default { Write-Host $(if ($cfg.AUTH_USER) { "Auth: ENABLED (user: $($cfg.AUTH_USER))" } else { "Auth: DISABLED" }) }
  }
}

function Cmd-Bench {
  $cfg = Load-Config
  $hhost = Get-HealthHost $cfg
  $hdrs = Get-AuthHeaders $cfg
  $hdrs["Content-Type"] = "application/json"
  $tmpl = @{ enable_thinking = $false }
  $body = @{
    model = $cfg.ALIAS
    messages = @(@{ role = "user"; content = "Write a Python LRU cache class with TTL expiration (under 35 lines) and a 2-line usage example." })
    max_tokens = 350
    temperature = 0.6
    chat_template_kwargs = $tmpl
  } | ConvertTo-Json -Depth 6
  Write-Host "Running benchmark against http://${hhost}:$($cfg.PORT)/v1/chat/completions ..."
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $res = Invoke-RestMethod -Uri "http://${hhost}:$($cfg.PORT)/v1/chat/completions" -Method Post -Headers $hdrs -Body $body -TimeoutSec 180
  $sw.Stop()
  $t = $res.timings
  Write-Host ("Elapsed:  {0:N2} s" -f $sw.Elapsed.TotalSeconds)
  if ($t) {
    Write-Host ("Prefill:  {0:N2} tok/s ({1} tokens)" -f $t.prompt_per_second, $t.prompt_n)
    Write-Host ("Decode:   {0:N2} tok/s ({1} tokens)" -f $t.predicted_per_second, $t.predicted_n)
  }
}

function Cmd-Logs {
  if (Test-Path "$LogFile.err") { Get-Content "$LogFile.err" -Tail 50 }
  elseif (Test-Path $LogFile) { Get-Content $LogFile -Tail 50 }
  else { Write-Host "No log file found at $LogFile" }
}

function Cmd-Uninstall($subArgs) {
  $uPs1 = Join-Path (Split-Path $PSCommandPath) "uninstall.ps1"
  $all = ($subArgs -contains "--all")
  $pm  = ($subArgs -contains "--purge-models") -or $all
  Cmd-Stop
  if (Test-Path $ConfDir) { Remove-Item -Recurse -Force $ConfDir }
  if ($pm) {
    Get-ChildItem -Path $ModelsRoot -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -like "Qwen4-35B-A3B-*" -or $_.Name -like "Inkling-2-Mini-Uncensored-*" } |
      ForEach-Object { Remove-Item -Recurse -Force $_.FullName; Write-Host "Removed $($_.FullName)" }
  }
  Write-Host "Removed config. To also remove $AppRoot and PATH entry, run uninstall.ps1."
}

function Show-Usage {
  @"
qwen4 (Windows) -- Run Qwen4-35B-A3B or Inkling-2-Mini-Uncensored locally via llama.cpp

Usage:
  qwen4 start [-d] [--ngl N] [--context N] [--port N] [--no-thinking]
  qwen4 stop
  qwen4 status
  qwen4 model [list | use <qwen4|qwen4-atomic|inkling|bilge> [QUANT] [--vision]]
  qwen4 engine [status|default|turboquant [--update]|<path>]  # Switch llama-server engine (auto-downloads TurboQuant+ release)
  qwen4 context [status|<N>|64k|128k|160k|196k|256k|1m]       # Show or change context window (+ sync Pi)
  qwen4 kv [status|turbo4/turbo3|turbo4/turbo2|k8v4|q8_0]     # Show or change KV cache quantization
  qwen4 llmtuning [status|on|off]                             # Toggle TurboQuant+ LLMTuning weight paging
  qwen4 profile [status|desktop|ultra|max16|1m|cool|turbo|balanced|lite|eco]
  qwen4 uncensored [on|off|status]                            # Toggle Heretic-v3 Uncensored LoRA (~190 MB)
  qwen4 censored [status]                                     # Switch to standard censored Qwen4
  qwen4 auth [status|show|random|off]
  qwen4 bench
  qwen4 logs
  qwen4 upgrade [--check|--cli|--engine|--force]              # Auto-download & install latest CLI + TurboQuant+ release
  qwen4 version
  qwen4 uninstall [--purge-models|--all]
"@ | Write-Host
}

switch ($Command.ToLowerInvariant()) {
  "start"      { Cmd-Start $Rest }
  "stop"       { Cmd-Stop }
  "status"     { Cmd-Status }
  "model"      { Cmd-Model $Rest }
  "profile"    { Cmd-Profile $Rest }
  "engine"     { Cmd-Engine $Rest }
  "context"    { Cmd-Context $Rest }
  "ctx"        { Cmd-Context $Rest }
  "kv"         { Cmd-Kv $Rest }
  "llmtuning"  { Cmd-LLMTuning $Rest }
  "uncensored" { Cmd-Uncensored $Rest }
  "censored"   { Cmd-Censored $Rest }
  "auth"       { Cmd-Auth $Rest }
  "bench"      { Cmd-Bench }
  "logs"       { Cmd-Logs }
  "upgrade"    { Cmd-Upgrade $Rest }
  "update"     { Cmd-Upgrade $Rest }
  "version"    { Write-Host "qwen4 $Qwen4Version" }
  "--version"  { Write-Host "qwen4 $Qwen4Version" }
  "-v"         { Write-Host "qwen4 $Qwen4Version" }
  "uninstall"  { Cmd-Uninstall $Rest }
  default      { Show-Usage }
}
