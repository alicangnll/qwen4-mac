#Requires -Version 5.1
<#
.SYNOPSIS
  One-line Windows installer for Qwen4-35B-A3B & Inkling-2-Mini-Uncensored (llama.cpp)
.EXAMPLE
  irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
  $env:MODEL="inkling"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
#>
param(
  [string]$Model = "",
  [string]$Quant = "",
  [switch]$Both,
  [switch]$Change,
  [switch]$Reconfigure,
  [switch]$Choose,
  [switch]$NoGui,
  [switch]$Yes,
  [switch]$NoStart
)

# Engine selection -- ASKED ON EVERY INSTALL, FIRST THING (before any
# remembered-choice shortcut), because the engine is a machine-level choice
# the user may want to flip between installs. Skipped only when ENGINE
# env/argument is set. $env:ENGINE is set so every later stage sees it.
if (-not $env:ENGINE -and -not ($Model -and $Model -ne "choose")) {
  $eSel = "__GUI_ERR__"
  try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "qwen4-mac Installer"
    $form.Size = New-Object System.Drawing.Size(560, 220)
    $form.StartPosition = "CenterScreen"
    $form.Topmost = $true
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = "Choose the llama-server engine (Recommended: TurboQuant+):"
    $lbl.Location = New-Object System.Drawing.Point(15, 12)
    $lbl.Size = New-Object System.Drawing.Size(520, 24)
    $form.Controls.Add($lbl)
    $list = New-Object System.Windows.Forms.ListBox
    $list.Location = New-Object System.Drawing.Point(15, 40)
    $list.Size = New-Object System.Drawing.Size(520, 96)
    [void]$list.Items.Add("TurboQuant+ (Recommended -- turbo4/turbo3 KV, LLMTuning, 160-256K ctx, prebuilt release)")
    [void]$list.Items.Add("Default llama.cpp (stock llama-server on PATH; switch later: qwen4 engine turboquant)")
    $list.SelectedIndex = 0
    $form.Controls.Add($list)
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = "Next"
    $btn.Location = New-Object System.Drawing.Point(440, 148)
    $btn.Size = New-Object System.Drawing.Size(95, 30)
    $btn.Add_Click({ $form.Tag = "OK"; $form.Close() })
    $form.Controls.Add($btn)
    $form.CancelButton = $btn
    [void]$form.ShowDialog()
    if ($form.Tag -eq "OK" -and $list.SelectedIndex -ge 0) {
      $eSel = $list.Items[$list.SelectedIndex]
    }
  } catch { $eSel = "__GUI_ERR__" }

  if ($eSel -eq "__GUI_ERR__" -or $eSel -eq "__CANCELLED__") {
    # Terminal fallback (SSH, server core, or WinForms unavailable)
    if ($eSel -eq "__CANCELLED__") { Write-Host "Installation cancelled."; exit 0 }
    Write-Host ""
    Write-Host "==> Choose inference engine (Recommended: TurboQuant+):"
    Write-Host "  1) TurboQuant+   <-- Recommended (turbo4/turbo3 KV, LLMTuning, prebuilt)"
    Write-Host "  2) Default       (stock llama-server; switch later: qwen4 engine turboquant)"
    $eans = Read-Host "Select engine [1-2] (Enter = Recommended)"
    $eSel = if ($eans -eq "2") { "Default llama.cpp (stock llama-server)" } else { "TurboQuant+ (prebuilt)" }
  }
  $env:ENGINE = if ($eSel -like "Default*") { "default" } else { "turboquant" }
  Write-Host "==> Selected engine: $env:ENGINE"
}

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RepoRaw       = if ($env:REPO_RAW) { $env:REPO_RAW.TrimEnd('/') } else { "https://raw.githubusercontent.com/alicangnll/qwen4-mac/main" }
$HfEndpoint    = if ($env:HF_ENDPOINT) { $env:HF_ENDPOINT.TrimEnd('/') } else { "" }
$Qwen4Repo           = "unsloth/Qwen4-35B-A3B-GGUF"
$HereticRel          = "OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF/resolve/main/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
$Qwen4AtomicRepo     = "AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF"
$InklingRepo         = "AtomicChat/Inkling-2-Mini-Uncensored-GGUF"
$InklingDspark       = "dspark-Inkling-2-Mini-Q8_0.gguf"
$BilgeRepo           = "DenizDius/Bilge-9B-Talimat-GGUF"
$BilgeTokenizerKind  = "compat"

$AppRoot       = Join-Path $env:LOCALAPPDATA "qwen4-mac"
$BinDir        = Join-Path $AppRoot "bin"
$LlamaDir      = Join-Path $AppRoot "llama.cpp"
$ConfDir       = Join-Path $env:USERPROFILE ".config\qwen4-mac"
$ConfigFile    = Join-Path $ConfDir "config.env"
$PrefFile      = Join-Path $ConfDir "installer.env"
$ModelsRoot    = Join-Path $env:USERPROFILE "models"

function Say($msg)  { Write-Host "==> " -ForegroundColor Cyan -NoNewline; Write-Host $msg }
function Ok($msg)   { Write-Host "  [OK] " -ForegroundColor Green -NoNewline; Write-Host $msg }
function Warn($msg) { Write-Host "  [!] " -ForegroundColor Yellow -NoNewline; Write-Host $msg }
function Die($msg)  { Write-Host "Error: $msg" -ForegroundColor Red; exit 1 }

function Normalize-Model([string]$raw) {
  $r = if ($raw) { $raw.Trim().ToLowerInvariant() } else { "qwen4" }
  switch ($r) {
    { $_ -in @("", "qwen4", "qwen4-35b", "qwen4-35b-a3b", "qwen4-standard", "qwen4-censored", "qwen4-atomic", "qwen4-uncensored", "qwen4-35b-a3b-uncensored") } { return "qwen4" }
    { $_ -in @("inkling", "inkling2", "inkling-2", "inkling-2-mini", "inkling2-mini", "inkling-2-mini-uncensored") } { return "inkling" }
    { $_ -in @("bilge", "bilge-9b", "bilge-talimat", "bilge-9b-talimat") } { return "bilge" }
    { $_ -in @("both", "all") } { return "both" }
    default { Die "Unsupported installer MODEL '$raw'. Installer models: qwen4, inkling, bilge, both. After install, switch to any Standard/Workstation/Mega model (gemma4, qwen38, nemotron, qwen38-flash, deepseek-v3.2, glm-5.4, glm-5.3, deepseek-v4.1, kimi-k3) with: qwen4 model <id>" }
  }
}

# 1. Detect Windows hardware (CPU, RAM, NVIDIA CUDA / AMD-Intel Vulkan GPU & VRAM)
$Arch = if ($env:PROCESSOR_ARCHITECTURE -match "ARM64") { "arm64" } else { "x64" }
$CpuName = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Name)
if (-not $CpuName) { $CpuName = $Arch }
$CpuName = $CpuName.Trim()

$MemBytes = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).TotalPhysicalMemory
$MemGb = if ($MemBytes) { [int][Math]::Round($MemBytes / 1GB) } else { 16 }

$GpuBackend = "cpu"
$GpuName = "CPU"
$VramGb = 0

$nvSmi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
if ($nvSmi) {
  try {
    $nvLine = (& nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>$null | Select-Object -First 1)
    if ($nvLine -and $nvLine.Contains(",")) {
      $parts = $nvLine.Split(",")
      $GpuName = $parts[0].Trim()
      $vmb = [int]($parts[1].Trim() -replace '[^0-9]', '')
      if ($vmb -gt 0) {
        $GpuBackend = "cuda"
        $VramGb = [int][Math]::Round($vmb / 1024.0)
      }
    }
  } catch {}
}

if ($GpuBackend -eq "cpu") {
  $gpus = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch "Microsoft Basic" }
  foreach ($g in $gpus) {
    if ($g.Name -match "AMD|Radeon|Intel.*Arc") {
      $GpuBackend = "vulkan"
      $GpuName = $g.Name.Trim()
      if ($g.AdapterRAM -and $g.AdapterRAM -gt 0) {
        $VramGb = [int][Math]::Round([double]$g.AdapterRAM / 1GB)
      }
      break
    }
  }
}

Say "Detected: Windows ($Arch) | $CpuName | ${MemGb} GB RAM | GPU: $GpuName$(if ($VramGb -gt 0) { " (${VramGb} GB VRAM, $GpuBackend)" } else { " ($GpuBackend)" })"
if ($MemGb -lt 16) {
  Die "At least 16 GB system RAM is required (detected ${MemGb} GB)."
}

# Effective tier uses VRAM when discrete GPU >= 8 GB, else system RAM
$TierGb = if ($VramGb -ge 8 -and $VramGb -lt $MemGb) { $VramGb } else { $MemGb }
$Q4AutoQ   = if ($TierGb -ge 32) { "UD-IQ4_XS" } elseif ($TierGb -ge 24) { "UD-IQ3_XXS" } else { "UD-IQ2_XXS" }
$Q4AutoSz  = if ($TierGb -ge 32) { "~31 GB" } elseif ($TierGb -ge 24) { "~26 GB" } else { "~23.4 GB" }
$Q4UAutoQ  = if ($TierGb -ge 36) { "AD-IQ4_XS" } elseif ($TierGb -ge 32) { "AD-IQ3_S" } elseif ($TierGb -ge 24) { "AD-IQ2_XS" } else { "AD-IQ2_XXS" }
$Q4UAutoSz = if ($TierGb -ge 36) { "~35.4 GB" } elseif ($TierGb -ge 32) { "~31.1 GB" } elseif ($TierGb -ge 24) { "~24.2 GB" } else { "~23.1 GB" }
$InkAutoQ  = if ($TierGb -ge 48) { "AD-Q6_K" } elseif ($TierGb -ge 32) { "AD-Q5_K" } elseif ($TierGb -ge 24) { "AD-IQ4_XS" } else { "AD-IQ2_M" }
$BilgeAutoQ = if ($TierGb -ge 32) { "Q6_K" } else { "Q4_K_M" }
$InkAutoSz = if ($TierGb -ge 48) { "23.9 GB" } elseif ($TierGb -ge 32) { "19.2 GB" } elseif ($TierGb -ge 24) { "15.1 GB" } else { "8.67 GB" }
$BilgeAutoSz = if ($TierGb -ge 32) { "7.42 GB" } else { "5.53 GB" }

# 2. Remembered installer choice or graphical Windows Forms picker
$ModelRaw = if ($Both.IsPresent) { "both" } elseif ($Model) { $Model } elseif ($env:MODEL) { $env:MODEL } else { "" }
$QuantRaw = if ($Quant) { $Quant } elseif ($env:QUANT) { $env:QUANT } else { "" }
$Uncensored = if ($env:UNCENSORED) { $env:UNCENSORED } else { "" }
$Vision     = if ($env:VISION) { $env:VISION } else { "" }
$ForceChange = $Change.IsPresent -or $Reconfigure.IsPresent -or $Choose.IsPresent -or ($env:CHANGE -eq "1") -or ($ModelRaw -eq "choose")
$ModelExplicit = ($ModelRaw -and $ModelRaw -ne "choose")

$UsedRemembered = $false
if (-not $ModelExplicit -and -not $ForceChange -and (Test-Path $PrefFile)) {
  $pref = @{}
  foreach ($line in Get-Content $PrefFile) {
    if ($line -match '^\s*([A-Za-z0-9_]+)\s*=\s*"?(.*?)"?\s*$') { $pref[$Matches[1]] = $Matches[2] }
  }
  if ($pref.SAVED_INSTALL_MODE) {
    $ModelRaw = $pref.SAVED_INSTALL_MODE
    if (-not $QuantRaw -and $pref.SAVED_QUANT) { $QuantRaw = $pref.SAVED_QUANT }
    if (-not $Uncensored -and $pref.SAVED_UNCENSORED) { $Uncensored = $pref.SAVED_UNCENSORED }
    if (-not $Vision -and $pref.SAVED_VISION) { $Vision = $pref.SAVED_VISION }
    $UsedRemembered = $true
    Ok "Using remembered choice: $ModelRaw$(if ($QuantRaw) { " ($QuantRaw)" }) (pass -Change or `$env:CHANGE='1' to pick again)"
  }
}
if (-not $Uncensored) { $Uncensored = "off" }
if (-not $Vision)     { $Vision = "off" }

$SkipGui = $UsedRemembered -or $ModelExplicit -or $NoGui.IsPresent -or $Yes.IsPresent -or ($env:NO_GUI -eq "1") -or ($env:YES -eq "1") -or ($env:SSH_CONNECTION)

function Show-WinFormsPicker([string]$Title, [string]$Subtitle, [string]$OkText, [string[]]$Items) {
  try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.Size = New-Object System.Drawing.Size(640, 360)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $form.BackColor = [System.Drawing.Color]::FromArgb(24, 24, 28)
    $form.ForeColor = [System.Drawing.Color]::FromArgb(236, 236, 240)
    $form.Font = New-Object System.Drawing.Font("Segoe UI", 10)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $Subtitle
    $lbl.Location = New-Object System.Drawing.Point(20, 16)
    $lbl.Size = New-Object System.Drawing.Size(585, 44)
    $lbl.ForeColor = [System.Drawing.Color]::FromArgb(200, 205, 215)
    $form.Controls.Add($lbl)

    $lb = New-Object System.Windows.Forms.ListBox
    $lb.Location = New-Object System.Drawing.Point(20, 68)
    $lb.Size = New-Object System.Drawing.Size(585, 195)
    $lb.BackColor = [System.Drawing.Color]::FromArgb(34, 34, 40)
    $lb.ForeColor = [System.Drawing.Color]::FromArgb(245, 245, 248)
    $lb.BorderStyle = "FixedSingle"
    $lb.ItemHeight = 28
    foreach ($it in $Items) { [void]$lb.Items.Add($it) }
    if ($lb.Items.Count -gt 0) { $lb.SelectedIndex = 0 }
    $form.Controls.Add($lb)

    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = $OkText
    $okBtn.Location = New-Object System.Drawing.Point(415, 276)
    $okBtn.Size = New-Object System.Drawing.Size(92, 34)
    $okBtn.FlatStyle = "Flat"
    $okBtn.BackColor = [System.Drawing.Color]::FromArgb(37, 99, 235)
    $okBtn.ForeColor = [System.Drawing.Color]::White
    $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.AcceptButton = $okBtn
    $form.Controls.Add($okBtn)

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = "Cancel"
    $cancelBtn.Location = New-Object System.Drawing.Point(513, 276)
    $cancelBtn.Size = New-Object System.Drawing.Size(92, 34)
    $cancelBtn.FlatStyle = "Flat"
    $cancelBtn.BackColor = [System.Drawing.Color]::FromArgb(55, 55, 65)
    $cancelBtn.ForeColor = [System.Drawing.Color]::White
    $cancelBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.CancelButton = $cancelBtn
    $form.Controls.Add($cancelBtn)

    $lb.Add_DoubleClick({ $form.DialogResult = [System.Windows.Forms.DialogResult]::OK; $form.Close() })

    $res = $form.ShowDialog()
    if ($res -ne [System.Windows.Forms.DialogResult]::OK -or -not $lb.SelectedItem) {
      return "__CANCELLED__"
    }
    return [string]$lb.SelectedItem
  } catch {
    return "__GUI_ERR__"
  }
}

if (-not $SkipGui) {
  $gpuSummary = if ($VramGb -gt 0) { "$GpuName (${VramGb} GB VRAM)" } else { "$GpuName" }
  $subtitle = "Detected: $CpuName | ${MemGb} GB RAM | $gpuSummary`nChoose what you want to install:"
  $opts = @(
    "1) Qwen4-35B-A3B -- Standard / Censored ($Q4AutoQ, $Q4AutoSz, 196K ctx)",
    "2) Qwen4-35B-A3B + Heretic-v3 Uncensored LoRA ($Q4AutoQ + 190 MB LoRA, 5ms censored toggle, 160K ctx)",
    "3) Inkling-2-Mini-Uncensored -- Best Cybersec/Code MoE ($InkAutoQ, $InkAutoSz, 256K ctx)",
    "4) Inkling-2-Mini-Uncensored + Vision ($InkAutoQ + 0.64 GB mmproj)",
    "5) Bilge-9B-Talimat -- Turkce dense chat (TUBITAK Bilge-9B-base turevi, $BilgeAutoQ, $BilgeAutoSz)",
    "6) Both Fast MoEs -- Qwen4 + Heretic-v3 + Inkling-2-Mini (install both)",
    "7) Custom -- Pick model, AtomicChat abliterated, or quantization manually..."
  )

  # Two-step flow: pick a model, then pick its quantization (Recommended preselected)
  function Pick-Quant([string]$stepTitle, [string[]]$options, [string]$recommended) {
    if ($QuantRaw) { Say "Quantization: $QuantRaw (from env/argument)"; return $QuantRaw }
    $sel = Show-WinFormsPicker "qwen4-mac Installer" $stepTitle "Next" $options
    if ($sel -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
    $q = $sel.Split(" ")[0]
    Say "Selected quantization: $q$(if ($q -eq $recommended) { '  (Recommended for this machine)' })"
    return $q
  }
  Say "Opening graphical model selector..."
  $picked = Show-WinFormsPicker "qwen4-mac Installer" $subtitle "Install" $opts

  if ($picked -eq "__GUI_ERR__") {
    Write-Host ""
    Say "Choose a model to install:"
    foreach ($o in $opts[0..4]) { Write-Host "  $o" }
    $ans = Read-Host "Select [1-5] (default 1, q to cancel)"
    if ($ans -match "^[qQ]$") { Say "Installation cancelled."; exit 0 }
    switch ($ans) {
      "2" { $ModelRaw = "qwen4"; $Uncensored = "on" }
      "3" { $ModelRaw = "inkling"; $Vision = "off" }
      "4" { $ModelRaw = "inkling"; $Vision = "on" }
      "5" { $ModelRaw = "bilge" }
      "6" { $ModelRaw = "both"; $Uncensored = "on" }
      default { $ModelRaw = "qwen4" }
    }
    # Terminal-mode quant step (Recommended shown inline)
    if (-not $QuantRaw) {
      Write-Host ""
      Say "Available quantizations (recommended first for ${MemGb} GB RAM):"
      switch -Wildcard ($ModelRaw) {
        { Normalize-Model $_ -eq "inkling" } {
          $quantList = @("AD-IQ2_M", "AD-IQ2_XXS", "AD-IQ2_S", "AD-IQ3_S", "AD-IQ4_XS", "AD-Q4_K", "AD-Q5_K", "AD-Q6_K", "Q8_0")
          $rec = $InkAutoQ
        }
        { Normalize-Model $_ -eq "bilge" } {
          $quantList = @("IQ4_XS", "Q4_K_S", "Q4_K_M", "Q5_K_S", "Q5_K_M", "Q6_K", "Q8_0")
          $rec = $BilgeAutoQ
        }
        { $_ -match "atomic" } {
          $quantList = @("AD-IQ2_XXS", "AD-IQ2_XS", "AD-IQ3_S", "AD-IQ4_XS", "AD-Q4_K_M", "AD-Q5_K_M", "AD-Q6_K", "Q8_0")
          $rec = $Q4UAutoQ
        }
        default {
          $quantList = @("UD-IQ2_XXS", "UD-IQ3_XXS", "UD-IQ4_XS")
          $rec = $Q4AutoQ
        }
      }
      $i = 1
      foreach ($q in $quantList) {
        $tag = if ($q -eq $rec) { "  <-- Recommended" } else { "" }
        Write-Host "  $i) $q$tag"
        $i++
      }
      $qans = Read-Host "Select quant [1-$($quantList.Count)] (Enter = Recommended)"
      if ($qans -match "^[qQ]$") { Say "Installation cancelled."; exit 0 }
      $qidx = 0
      if ([int]::TryParse($qans, [ref]$qidx) -and $qidx -ge 1 -and $qidx -le $quantList.Count) {
        $QuantRaw = $quantList[$qidx - 1]
      } else {
        $QuantRaw = $rec
      }
      Say "Selected quantization: $QuantRaw$(if ($QuantRaw -eq $rec) { '  (Recommended)' })"
    }
    # Terminal-mode engine step
    if (-not $env:ENGINE) {
    }
  } elseif ($picked -eq "__CANCELLED__") {
    Say "Installation cancelled."
    exit 0
  } else {
    switch -Wildcard ($picked) {
      "1)*" {
        $ModelRaw = "qwen4"; $Uncensored = "off"; $Vision = "off"
        $QuantRaw = Pick-Quant "Choose Qwen4-35B-A3B Unsloth quantization:" @(
          "UD-IQ2_XXS (~23.4 GB -- Recommended for 16 GB)",
          "UD-IQ3_XXS (~26 GB -- Recommended for 24 GB)",
          "UD-IQ4_XS (~31 GB -- Recommended for 32 GB+)"
        ) $Q4AutoQ
      }
      "2)*" {
        $ModelRaw = "qwen4"; $Uncensored = "on"; $Vision = "off"
        $QuantRaw = Pick-Quant "Choose Qwen4-35B-A3B Unsloth quantization:" @(
          "UD-IQ2_XXS (~23.4 GB -- Recommended for 16 GB)",
          "UD-IQ3_XXS (~26 GB -- Recommended for 24 GB)",
          "UD-IQ4_XS (~31 GB -- Recommended for 32 GB+)"
        ) $Q4AutoQ
      }
      "3)*" {
        $ModelRaw = "inkling"; $Vision = "off"
        $QuantRaw = Pick-Quant "Choose Inkling-2-Mini quantization:" @(
          "AD-IQ2_M (8.67 GB -- Recommended for 16 GB)",
          "AD-IQ2_XXS (10.51 GB)",
          "AD-IQ3_S (13.34 GB -- 24 GB)",
          "AD-IQ4_XS (15.08 GB -- 24 GB recommended)",
          "AD-Q4_K (16.53 GB)",
          "AD-Q5_K (19.16 GB -- Recommended for 32 GB)",
          "AD-Q6_K (23.87 GB -- 48 GB+)"
        ) $InkAutoQ
      }
      "4)*" {
        $ModelRaw = "inkling"; $Vision = "on"
        $QuantRaw = Pick-Quant "Choose Inkling-2-Mini quantization:" @(
          "AD-IQ2_M (8.67 GB -- Recommended for 16 GB)",
          "AD-IQ2_XXS (10.51 GB)",
          "AD-IQ3_S (13.34 GB -- 24 GB)",
          "AD-IQ4_XS (15.08 GB -- 24 GB recommended)",
          "AD-Q4_K (16.53 GB)",
          "AD-Q5_K (19.16 GB -- Recommended for 32 GB)",
          "AD-Q6_K (23.87 GB -- 48 GB+)"
        ) $InkAutoQ
      }
      "5)*" {
        $ModelRaw = "bilge"
        $QuantRaw = Pick-Quant "Choose Bilge-9B-Talimat quantization:" @(
          "IQ4_XS (5.00 GB)",
          "Q4_K_S (5.27 GB)",
          "Q4_K_M (5.53 GB -- Recommended for 16 GB)",
          "Q5_K_M (6.44 GB)",
          "Q6_K (7.42 GB -- Recommended for 32 GB+)",
          "Q8_0 (9.60 GB -- highest fidelity)"
        ) $BilgeAutoQ
      }
      "6)*" {
        $ModelRaw = "both"; $Uncensored = "on"; $Vision = "off"
        $QuantRaw = Pick-Quant "Choose Qwen4-35B-A3B Unsloth quantization (Inkling gets its own recommended):" @(
          "UD-IQ2_XXS (~23.4 GB -- Recommended for 16 GB)",
          "UD-IQ3_XXS (~26 GB -- Recommended for 24 GB)",
          "UD-IQ4_XS (~31 GB -- Recommended for 32 GB+)"
        ) $Q4AutoQ
      }
      "7)*" {
        $mPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 1/3" "Choose base model:" "Next" @(
          "Qwen4-35B-A3B (Unsloth -- censored + optional 190 MB Heretic-v3 LoRA)",
          "Qwen4-35B-A3B AtomicChat (optional baked abliterated AD-IQ2_XXS, 196K ctx)",
          "Inkling-2-Mini-Uncensored (26B MoE / 3.4B active, best cybersec/coding, 8.67 GB)",
          "Bilge-9B-Talimat (TUBITAK Bilge-9B-base turevi, Turkce dense chat, 5.53 GB)"
        )
        if ($mPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
        if ($mPick -like "Bilge*") {
          $ModelRaw = "bilge"
          $qPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 2/2" "Choose Bilge quantization (recommended: $BilgeAutoQ):" "Install" @(
            "IQ4_XS (5.00 GB)",
            "Q4_K_S (5.27 GB)",
            "Q4_K_M (5.53 GB -- recommended)",
            "Q5_K_S (6.29 GB)",
            "Q5_K_M (6.44 GB)",
            "Q6_K (7.42 GB)",
            "Q8_0 (9.60 GB)"
          )
          if ($qPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $Quant = ($qPick -split " ")[0]
        }
        elseif ($mPick -like "Inkling*") {
          $ModelRaw = "inkling"
          $qPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 2/3" "Choose quantization (recommended: $InkAutoQ):" "Next" @(
            "AD-IQ2_M (8.67 GB -- 16 GB recommended)",
            "AD-IQ2_XXS (10.51 GB -- 16 GB)",
            "AD-IQ2_S (11.64 GB -- 16 GB tight)",
            "AD-IQ3_S (13.34 GB -- 24 GB)",
            "AD-IQ4_XS (15.08 GB -- 24 GB recommended)",
            "AD-Q4_K (16.53 GB -- 24 GB+)",
            "AD-Q5_K (19.16 GB -- 32 GB recommended)",
            "AD-Q6_K (23.87 GB -- 48 GB+)",
            "Q8_0 (27.82 GB -- 64 GB+)"
          )
          if ($qPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $QuantRaw = $qPick.Split(" ")[0]
          $vPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 3/3" "Include Vision projector (+0.64 GB mmproj)?" "Install" @(
            "Yes -- Add Vision Projector (+0.64 GB mmproj)",
            "No -- Text Only"
          )
          if ($vPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $Vision = if ($vPick -like "Yes*") { "on" } else { "off" }
        } elseif ($mPick -like "*AtomicChat*") {
          $ModelRaw = "qwen4-atomic"
          $Uncensored = "baked-atomic"
          $qPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 2/2" "Choose AtomicChat quantization (recommended: $Q4UAutoQ):" "Install" @(
            "AD-IQ2_XXS (~23.1 GB -- 16 GB recommended)",
            "AD-IQ2_XS (~24.2 GB -- 24 GB recommended)",
            "AD-IQ3_S (~31.1 GB -- 32 GB recommended)",
            "AD-IQ4_XS (~35.4 GB -- 36 GB+ recommended)"
          )
          if ($qPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $QuantRaw = $qPick.Split(" ")[0]
        } else {
          $ModelRaw = "qwen4"
          $qPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 2/3" "Choose Unsloth quantization (recommended: $Q4AutoQ):" "Next" @(
            "UD-IQ2_XXS (~23.4 GB -- 16 GB recommended)",
            "UD-IQ3_XXS (~26 GB -- 24 GB recommended)",
            "UD-IQ4_XS (~31 GB -- 32 GB+ recommended)"
          )
          if ($qPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $QuantRaw = $qPick.Split(" ")[0]
          $uPick = Show-WinFormsPicker "qwen4-mac Installer -- Step 3/3" "Enable 190 MB Heretic-v3 Uncensored LoRA?" "Install" @(
            "Yes -- Enable Heretic-v3 Uncensored LoRA (+190 MB)",
            "No -- Standard Censored Qwen4-35B-A3B"
          )
          if ($uPick -eq "__CANCELLED__") { Say "Installation cancelled."; exit 0 }
          $Uncensored = if ($uPick -like "Yes*") { "on" } else { "off" }
        }
      }
    }

  }
}


$IsQwen4Atomic = ($ModelRaw -match "atomic") -or ($QuantRaw -like "AD-*" -and (Normalize-Model $ModelRaw) -eq "qwen4")
if ($IsQwen4Atomic) { $Uncensored = "baked-atomic" }
$InstallMode = Normalize-Model $ModelRaw
$InstallBoth = ($InstallMode -eq "both")
$ModelId = if ($InstallBoth) {
  $dm = if ($env:DEFAULT_MODEL) { Normalize-Model $env:DEFAULT_MODEL } else { "qwen4" }
  if ($dm -eq "both") { "qwen4" } else { $dm }
} else { $InstallMode }

# Save remembered installer choice (override anytime with -Change or -Model <qwen4|inkling|both>)
New-Item -ItemType Directory -Force -Path $ConfDir | Out-Null
@(
  "SAVED_INSTALL_MODE=`"$InstallMode`"",
  "SAVED_QUANT=`"$QuantRaw`"",
  "SAVED_UNCENSORED=`"$Uncensored`"",
  "SAVED_VISION=`"$Vision`""
) | Set-Content -Path $PrefFile -Encoding UTF8
$HostAddr = if ($env:HOST) { $env:HOST } else { "0.0.0.0" }
$Port     = if ($env:PORT) { $env:PORT } else { "8080" }
$Slots    = if ($env:SLOTS) { $env:SLOTS } else { "1" }
$AuthMode = if ($env:AUTH) { $env:AUTH } else { "on" }
$AuthUser = if ($env:AUTH_USER) { $env:AUTH_USER } else { "" }
$AuthPass = if ($env:AUTH_PASS) { $env:AUTH_PASS } else { "" }
if ($AuthMode -ne "off" -and $AuthMode -ne "0") {
  if (-not $AuthUser) { $AuthUser = "admin" }
  if (-not $AuthPass) {
    $bytes = New-Object byte[] 18
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $AuthPass = [Convert]::ToBase64String($bytes).Replace('+', '-').Replace('/', '_').TrimEnd('=')
  }
}

if ($ModelId -eq "bilge") {
  $ModelDisplay = "Bilge-9B-Talimat"
  $QuantFinal   = if ($QuantRaw) { $QuantRaw } else { $BilgeAutoQ }
  $ValidBilge = @("IQ4_XS","Q4_K_S","Q4_K_M","Q5_K_S","Q5_K_M","Q6_K","Q8_0")
  if ($ValidBilge -notcontains $QuantFinal) { Die "Unsupported QUANT '$QuantFinal' for bilge." }
  $ModelDir   = if ($env:MODEL_DIR) { $env:MODEL_DIR } else { Join-Path $ModelsRoot "Bilge-9B-Talimat-$BilgeTokenizerKind-$QuantFinal" }
  $ModelFname = "Bilge-9B-Talimat-$BilgeTokenizerKind-$QuantFinal.gguf"
  $ModelFile  = Join-Path $ModelDir $ModelFname
  $Alias      = if ($env:ALIAS) { $env:ALIAS } else { "bilge-9b" }
  $Mtp        = "off"
  $MtpMax     = "0"
  $LazyMode   = "on"
  $Uncensored = "off"
  $MmprojFile = ""
  $DsparkFile = ""
  # Bilge-9B-Talimat has a native 40K (40960) context window; with TurboQuant+,
  # dense f16 K / turbo4 V delivers ~99% of f16/f16 decode speed with half the KV.
  $isTurboBilge = ($EnginePicked -eq "turboquant" -or $env:ENGINE -eq "turboquant" -or (-not $env:ENGINE -and -not $EnginePicked))
  $Context    = if ($env:CONTEXT) { $env:CONTEXT }
                elseif ($isTurboBilge -or $TierGb -ge 24) { "40960" } else { "32768" }
  $BatchSize  = if ($env:BATCH_SIZE) { $env:BATCH_SIZE } else { "1024" }
  $UbatchSize = if ($env:UBATCH_SIZE) { $env:UBATCH_SIZE } else { "256" }
  $KvType     = if ($env:KV_TYPE) { $env:KV_TYPE } elseif ($isTurboBilge) { "f16" } else { "q8_0" }
  $KvTypeK    = if ($env:KV_TYPE_K) { $env:KV_TYPE_K } elseif ($isTurboBilge) { "f16" } else { $KvType }
  $KvTypeV    = if ($env:KV_TYPE_V) { $env:KV_TYPE_V } elseif ($isTurboBilge) { "turbo4" } else { $KvType }
} elseif ($ModelId -eq "inkling") {
  $ModelDisplay = "Inkling-2-Mini-Uncensored"
  $QuantFinal   = if ($QuantRaw) { $QuantRaw } else { $InkAutoQ }
  $ValidInk = @("AD-IQ2_M","AD-IQ2_XXS","AD-IQ2_S","AD-IQ3_XXS","AD-IQ3_S","AD-IQ4_XS","AD-Q4_K","AD-Q5_K","AD-Q6_K","Q8_0")
  if ($ValidInk -notcontains $QuantFinal) { Die "Unsupported QUANT '$QuantFinal' for inkling." }
  $ModelDir   = if ($env:MODEL_DIR) { $env:MODEL_DIR } else { Join-Path $ModelsRoot "Inkling-2-Mini-Uncensored-$QuantFinal" }
  $ModelFname = "Inkling-2-Mini-Uncensored-$QuantFinal.gguf"
  $ModelFile  = Join-Path $ModelDir $ModelFname
  $Alias      = if ($env:ALIAS) { $env:ALIAS } else { "inkling-2-mini-uncensored" }
  $Mtp        = "off"
  $MtpMax     = "0"
  $LazyMode   = "off"
  $Uncensored = "baked"
  $MmprojQ    = if ($env:MMPROJ_QUANT) { $env:MMPROJ_QUANT } elseif ($TierGb -lt 24) { "F16" } else { "BF16" }
  $MmprojFile = if ($Vision -eq "on" -or $Vision -eq "1") { Join-Path $ModelDir "mmproj-Inkling-2-Mini-Uncensored-$MmprojQ.gguf" } else { "" }
  $DsparkFile = Join-Path $ModelDir $InklingDspark
  $Mtp        = "on"
  $MtpMax     = "3"
  # Windows has no wired-limit cap. TurboQuant's turbo4/turbo3 KV keeps 196K
  # affordable, so when the TurboQuant engine is selected the full context
  # ships by default; with stock llama.cpp (f16 KV) the defaults are
  # conservative because oversized commit charge can hard-crash the box.
  $Context    = if ($env:CONTEXT) { $env:CONTEXT }
                elseif ($EnginePicked -eq "turboquant" -or $env:ENGINE -eq "turboquant") { "196608" }
                elseif ($TierGb -ge 48) { "131072" } elseif ($TierGb -ge 32) { "81920" } elseif ($TierGb -ge 24) { "65536" } else { "32768" }
  $BatchSize  = if ($env:BATCH_SIZE) { $env:BATCH_SIZE } else { "1024" }
  $UbatchSize = if ($env:UBATCH_SIZE) { $env:UBATCH_SIZE } else { "256" }
  $KvType     = if ($env:KV_TYPE) { $env:KV_TYPE } else { "q8_0" }
  $KvTypeK    = if ($env:KV_TYPE_K) { $env:KV_TYPE_K } else { $KvType }
  $KvTypeV    = if ($env:KV_TYPE_V) { $env:KV_TYPE_V } elseif ($TierGb -lt 24) { "q4_0" } else { $KvType }
} else {
  if ($IsQwen4Atomic) {
    $ModelDisplay = "Qwen4-35B-A3B-AtomicChat"
    $QuantFinal   = if ($QuantRaw) { $QuantRaw } else { $Q4UAutoQ }
    $ModelDir     = if ($env:MODEL_DIR) { $env:MODEL_DIR } else { Join-Path $ModelsRoot "Qwen4-35B-A3B-Uncensored-$QuantFinal" }
  } else {
    $ModelDisplay = "Qwen4-35B-A3B"
    $QuantFinal   = if ($QuantRaw) { $QuantRaw } else { $Q4AutoQ }
    $ModelDir     = if ($env:MODEL_DIR) { $env:MODEL_DIR } else { Join-Path $ModelsRoot "Qwen4-35B-A3B-$QuantFinal" }
  }
  $ModelFile  = ""
  $MmprojFile = ""
  $DsparkFile = ""
  $Alias      = if ($env:ALIAS) { $env:ALIAS } else { "qwen4-35b-a3b" }
  $Mtp        = if ($env:MTP) { $env:MTP } else { "on" }
  $MtpMax     = if ($env:MTP_MAX) { $env:MTP_MAX } else { "2" }
  $LazyMode   = if ($env:LAZY_MODE) { $env:LAZY_MODE } elseif ($MemGb -ge 48) { "off" } else { "on" }
  # Windows has no wired-limit cap. TurboQuant's turbo4/turbo3 KV keeps 196K
  # affordable, so when the TurboQuant engine is selected the full context
  # ships by default; with stock llama.cpp (f16 KV) the defaults are
  # conservative because oversized commit charge can hard-crash the box.
  $Context    = if ($env:CONTEXT) { $env:CONTEXT }
                elseif ($EnginePicked -eq "turboquant" -or $env:ENGINE -eq "turboquant") { "196608" }
                elseif ($TierGb -ge 48) { "131072" } elseif ($TierGb -ge 32) { "81920" } elseif ($TierGb -ge 24) { "65536" } else { "32768" }
  $BatchSize  = if ($env:BATCH_SIZE) { $env:BATCH_SIZE } else { "1024" }
  $UbatchSize = if ($env:UBATCH_SIZE) { $env:UBATCH_SIZE } else { "256" }
  $KvType     = if ($env:KV_TYPE) { $env:KV_TYPE } else { "q8_0" }
  $KvTypeK    = if ($env:KV_TYPE_K) { $env:KV_TYPE_K } else { $KvType }
  $KvTypeV    = if ($env:KV_TYPE_V) { $env:KV_TYPE_V } else { $KvType }
}

$Ngl = if ($env:NGL) { $env:NGL } elseif ($GpuBackend -eq "cpu") { "0" } elseif ($VramGb -ge 12) { "99" } elseif ($VramGb -ge 8) { "35" } else { "20" }
Ok "Selected: $ModelDisplay ($QuantFinal) | -ngl $Ngl | -c $Context | KV $KvTypeK/$KvTypeV | host $HostAddr"

# 3b. Preinstall TurboQuant+ engine BEFORE the multi-GB model download,
# so a Ctrl+C during the model download still leaves the chosen engine on disk.
# Standalone downloader (no qwen4.ps1 dependency yet).
$TurboQuantDir = Join-Path $env:USERPROFILE ".local\lib\turboquant"
$TurboQuantExe = Join-Path $TurboQuantDir "llama-server.exe"
$TurboQuantReady = $false
$TqBackend = if ($env:TURBOQUANT_BACKEND) { $env:TURBOQUANT_BACKEND.Trim().ToLowerInvariant() } elseif ($GpuBackend -eq "cuda") { "cuda" } else { "cpu" }
$TqPreferredAsset = if ($TqBackend -eq "cuda") { "turboquant-llama-windows-x64-cuda.zip" } else { "turboquant-llama-windows-x64.zip" }
$TqFallbackAsset  = "turboquant-llama-windows-x64.zip"
$NeedsCudaUpgrade = ($TqBackend -eq "cuda") -and (Test-Path $TurboQuantExe) -and -not (Test-Path (Join-Path $TurboQuantDir "ggml-cuda.dll"))
if (-not $env:ENGINE -or $env:ENGINE -eq "turboquant") {
  if (-not (Test-Path $TurboQuantExe) -or $NeedsCudaUpgrade) {
    if ($NeedsCudaUpgrade) {
      Say "Upgrading TurboQuant+ engine from CPU to CUDA ($TqPreferredAsset)..."
    } else {
      Say "Preinstalling TurboQuant+ engine ($TqPreferredAsset, before the model download)..."
    }
    try {
      $asset = $null; $tag = ""; $pickedAsset = $TqPreferredAsset; $assetUpdated = ""
      try {
        $rels = Invoke-RestMethod -Uri "https://api.github.com/repos/alicangnll/turboquant_plus/releases?per_page=10" -Headers @{ "User-Agent" = "qwen4-mac" } -ErrorAction Stop
        $wantList = if ($TqPreferredAsset -ne $TqFallbackAsset) { @($TqPreferredAsset, $TqFallbackAsset) } else { @($TqPreferredAsset) }
        foreach ($want in $wantList) {
          foreach ($r in $rels) {
            foreach ($a in $r.assets) {
              if ($a.name -eq $want -and $a.browser_download_url) {
                $asset = $a.browser_download_url
                $tag = [string]$r.tag_name
                $pickedAsset = $want
                $assetUpdated = [string]$a.updated_at
                break
              }
            }
            if ($asset) { break }
          }
          if ($asset) { break }
        }
        if ($asset -and $TqBackend -eq "cuda" -and $pickedAsset -ne $TqPreferredAsset) {
          Warn "$TqPreferredAsset not published yet -- falling back to $pickedAsset."
        }
      } catch {
        Write-Host "  [!] GitHub API unreachable -- trying direct download URL..."
      }
      if (-not $asset) {
        # API failed/blocked: try the latest release direct URL
        $tag = "latest"
        $pickedAsset = $TqPreferredAsset
        $asset = "https://github.com/alicangnll/turboquant_plus/releases/latest/download/$pickedAsset"
      }
      if ($asset) {
        $tmpTq = Join-Path $env:TEMP ("tq-pre-" + [guid]::NewGuid().ToString("N"))
        New-Item -ItemType Directory -Force -Path $tmpTq | Out-Null
        $zTq = Join-Path $tmpTq $pickedAsset
        & curl.exe -fL --retry 4 --retry-delay 2 --progress-bar -o $zTq $asset
        if ($LASTEXITCODE -ne 0 -and $pickedAsset -ne $TqFallbackAsset) {
          Warn "Download of $pickedAsset failed -- retrying CPU package ($TqFallbackAsset)..."
          $pickedAsset = $TqFallbackAsset
          $zTq = Join-Path $tmpTq $pickedAsset
          $asset = "https://github.com/alicangnll/turboquant_plus/releases/latest/download/$pickedAsset"
          & curl.exe -fL --retry 4 --retry-delay 2 --progress-bar -o $zTq $asset
        }
        if ($LASTEXITCODE -eq 0) {
          Expand-Archive -Path $zTq -DestinationPath $tmpTq -Force
          $foundTq = Get-ChildItem -Path $tmpTq -Recurse -Filter "llama-server.exe" | Select-Object -First 1
          if ($foundTq) {
            Get-Process -Name "llama-server" -ErrorAction SilentlyContinue | ForEach-Object {
              try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch {}
            }
            New-Item -ItemType Directory -Force -Path $TurboQuantDir | Out-Null
            Get-ChildItem -Path $TurboQuantDir -Filter "*.dll" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            Get-ChildItem -Path $foundTq.DirectoryName | Copy-Item -Destination $TurboQuantDir -Recurse -Force
            if (-not $assetUpdated) { $assetUpdated = (Get-Date -Format o) }
            "$tag|$assetUpdated|$pickedAsset" | Set-Content -Path (Join-Path $TurboQuantDir ".release_stamp") -Encoding UTF8
            $TurboQuantReady = $true
            Ok "TurboQuant+ preinstalled ($tag, $pickedAsset): $TurboQuantExe"
          }
        }
        Remove-Item -Recurse -Force $tmpTq -ErrorAction SilentlyContinue
      } else {
        Warn "TurboQuant+ release not published yet -- will fall back to stock llama-server."
      }
    } catch {
      Warn "TurboQuant+ preinstall failed -- will fall back to stock llama-server."
    }
  } else {
    $TurboQuantReady = $true
    Ok "TurboQuant+ already installed: $TurboQuantExe"
  }
}



if ($TurboQuantReady) { $LlamaExe = $TurboQuantExe; $LlamaServerReady = $TurboQuantExe }


# 3. Install or update llama.cpp official Windows binaries
New-Item -ItemType Directory -Force -Path $BinDir, $ConfDir, $ModelDir | Out-Null

function Find-LlamaServer {
  $cand = @(
    (Join-Path $LlamaDir "llama-server.exe"),
    (Join-Path $BinDir "llama-server.exe")
  )
  foreach ($c in $cand) { if (Test-Path $c) { return $c } }
  $cmd = Get-Command llama-server.exe -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  return $null
}

function Test-LlamaSupportsLazy([string]$exe) {
  if (-not $exe -or -not (Test-Path $exe)) { return $false }
  try {
    $help = (& $exe --help 2>&1 | Out-String)
    return ($help -match "--lazy-mode")
  } catch { return $false }
}

$LlamaExe = Find-LlamaServer
# ENGINE=turboquant + preinstalled TurboQuant: skip the ~400 MB stock
# llama.cpp download entirely — TurboQuant llama-server is the active engine.
if (-not (Test-LlamaSupportsLazy $LlamaExe) -and -not ($env:ENGINE -eq "turboquant" -and $TurboQuantReady)) {
  Say "Installing latest official llama.cpp Windows ($GpuBackend/$Arch) binaries..."
  $wantPat = if ($Arch -eq "arm64") {
    if ($GpuBackend -eq "vulkan") { "bin-win-vulkan-arm64.zip" } else { "bin-win-cpu-arm64.zip" }
  } else {
    if ($GpuBackend -eq "cuda") { "bin-win-cuda-12.4-x64.zip" }
    elseif ($GpuBackend -eq "vulkan") { "bin-win-vulkan-x64.zip" }
    else { "bin-win-cpu-x64.zip" }
  }
  $cudartPat = if ($GpuBackend -eq "cuda" -and $Arch -eq "x64") { "cudart-llama-bin-win-cuda-12.4-x64.zip" } else { "" }

  $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=10" -Headers @{ "User-Agent" = "qwen4-mac-installer" }
  $mainUrl = $null; $cudartUrl = $null
  foreach ($rel in $releases) {
    foreach ($a in $rel.assets) {
      if ($a.name -like "llama-*$wantPat") { $mainUrl = $a.browser_download_url }
      if ($cudartPat -and $a.name -eq $cudartPat) { $cudartUrl = $a.browser_download_url }
    }
    if ($mainUrl) { break }
  }
  if (-not $mainUrl) { Die "Could not locate llama.cpp Windows release asset ($wantPat). Install manually from https://github.com/ggml-org/llama.cpp/releases" }

  $tmpDir = Join-Path $env:TEMP ("qwen4-llama-" + [Guid]::NewGuid().ToString("N"))
  New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
  if (Test-Path $LlamaDir) { Remove-Item -Recurse -Force $LlamaDir }
  New-Item -ItemType Directory -Force -Path $LlamaDir | Out-Null

  try {
    foreach ($u in @($mainUrl, $cudartUrl)) {
      if (-not $u) { continue }
      $zName = [System.IO.Path]::GetFileName($u)
      $zPath = Join-Path $tmpDir $zName
      Say "Downloading $zName..."
      & curl.exe -fL --retry 4 --retry-delay 2 --progress-bar -o $zPath $u
      if ($LASTEXITCODE -ne 0) { Die "Failed to download $zName" }
      Expand-Archive -Path $zPath -DestinationPath $LlamaDir -Force
    }
  } finally {
    Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
  }

  $foundExe = Get-ChildItem -Path $LlamaDir -Recurse -Filter "llama-server.exe" | Select-Object -First 1
  if (-not $foundExe) { Die "llama-server.exe not found after extracting archive." }
  if ($foundExe.DirectoryName -ne $LlamaDir) {
    Get-ChildItem -Path $foundExe.DirectoryName | Copy-Item -Destination $LlamaDir -Recurse -Force
  }
  $LlamaExe = Join-Path $LlamaDir "llama-server.exe"
}
Ok "llama-server ready: $LlamaExe"

# 4. Install qwen4.ps1 + qwen4.cmd CLI shim & add to User PATH
$CliPs1 = Join-Path $BinDir "qwen4.ps1"
$CliCmd = Join-Path $BinDir "qwen4.cmd"

$LocalCli = if ($PSScriptRoot) { Join-Path $PSScriptRoot "qwen4.ps1" } else { "" }
if ($LocalCli -and (Test-Path $LocalCli)) {
  Copy-Item -Path $LocalCli -Destination $CliPs1 -Force
} else {
  & curl.exe -fsSL "$RepoRaw/qwen4.ps1" -o $CliPs1
  if ($LASTEXITCODE -ne 0) { Die "Failed to download qwen4.ps1 from $RepoRaw/qwen4.ps1" }
}

@"
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0qwen4.ps1" %*
"@ | Set-Content -Path $CliCmd -Encoding ASCII

$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not $userPath) { $userPath = "" }
if (($userPath -split ';') -notcontains $BinDir) {
  $newPath = if ($userPath) { "$userPath;$BinDir" } else { $BinDir }
  [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
  $env:Path = "$BinDir;$env:Path"
  Ok "Added $BinDir to User PATH"
}


# 5. Auto-select fastest HuggingFace mirror & download GGUF model files (resumable curl.exe; set $env:USE_ARIA2="1" for aria2c)
function Select-FastestHfEndpoint([string]$RelPath) {
  if ($HfEndpoint) { return $HfEndpoint }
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
  Ok ("Auto-selected fastest mirror: $bestEp (" + ($parts -join ", ") + ")")
  return $bestEp
}

function Invoke-ResumableDownload([string]$Url, [string]$Dest) {
  $aria = Get-Command aria2c.exe -ErrorAction SilentlyContinue
  if ($env:USE_ARIA2 -eq "1" -and $aria -and (-not (Test-Path $Dest) -or (Test-Path "$Dest.aria2"))) {
    & $aria.Source -c -x 16 -s 16 --min-split-size=4M --file-allocation=none --auto-file-renaming=false --allow-overwrite=true --console-log-level=warn --summary-interval=5 -d (Split-Path $Dest) -o (Split-Path $Dest -Leaf) $Url
    if ($LASTEXITCODE -ne 0) { Die "Download interrupted for $Dest. Re-run the installer to resume." }
    return
  }
  & curl.exe -fL -C - --retry 5 --retry-delay 3 --progress-bar -o $Dest $Url
  if ($LASTEXITCODE -ne 0) { Die "Download interrupted for $Dest. Re-run the installer to resume." }
}

if ($ModelId -eq "inkling") {
  $HfEndpoint = Select-FastestHfEndpoint "$InklingRepo/resolve/main/$ModelFname"
} elseif ($IsQwen4Atomic) {
  $HfEndpoint = Select-FastestHfEndpoint "$Qwen4AtomicRepo/resolve/main/Qwen4-35B-A3B-Uncensored-$QuantFinal-00001-of-00002.gguf"
} else {
  $HfEndpoint = Select-FastestHfEndpoint "$Qwen4Repo/resolve/main/$QuantFinal/Qwen4-35B-A3B-$QuantFinal-00001-of-00002.gguf"
}

if ($ModelId -eq "bilge") {
  Say "Downloading $ModelDisplay $QuantFinal (compat tokenizer, resumable)..."
  Invoke-ResumableDownload "$HfEndpoint/$BilgeRepo/resolve/main/$ModelFname" $ModelFile
  Ok "Model ready: $ModelFile"
} elseif ($ModelId -eq "inkling") {
  $repoUse = $InklingRepo
  Say "Downloading $ModelDisplay $QuantFinal (resumable)..."
  Invoke-ResumableDownload "$HfEndpoint/$repoUse/resolve/main/$ModelFname" $ModelFile
  Ok "Model ready: $ModelFile"
  try {
    Say "Downloading $ModelDisplay DSpark MTP draft head (~0.50 GB)..."
    Invoke-ResumableDownload "$HfEndpoint/$repoUse/resolve/main/$InklingDspark" $DsparkFile
    Ok "DSpark MTP draft head ready: $DsparkFile"
  } catch {
    Warn "DSpark MTP draft download skipped; Inkling will run without speculative decoding."
    $DsparkFile = ""
    $Mtp = "off"
    $MtpMax = "0"
  }
  if ($MmprojFile) {
    $mmName = [System.IO.Path]::GetFileName($MmprojFile)
    Say "Downloading $ModelDisplay vision projector ($MmprojQ)..."
    Invoke-ResumableDownload "$HfEndpoint/$repoUse/resolve/main/$mmName" $MmprojFile
    Ok "Vision projector ready: $MmprojFile"
  }
} elseif ($IsQwen4Atomic) {
  $s1 = "Qwen4-35B-A3B-Uncensored-$QuantFinal-00001-of-00002.gguf"
  $s2 = "Qwen4-35B-A3B-Uncensored-$QuantFinal-00002-of-00002.gguf"
  $p1 = Join-Path $ModelDir $s1
  $p2 = Join-Path $ModelDir $s2
  Say "Downloading Qwen4-35B-A3B-AtomicChat ($QuantFinal, 2 shards, resumable)..."
  Invoke-ResumableDownload "$HfEndpoint/$Qwen4AtomicRepo/resolve/main/$s1" $p1
  Ok "Shard 1 ready: $p1"
  Invoke-ResumableDownload "$HfEndpoint/$Qwen4AtomicRepo/resolve/main/$s2" $p2
  Ok "Shard 2 ready (Engram table): $p2"
} else {
  $s1 = "Qwen4-35B-A3B-$QuantFinal-00001-of-00002.gguf"
  $s2 = "Qwen4-35B-A3B-$QuantFinal-00002-of-00002.gguf"
  $p1 = Join-Path $ModelDir $s1
  $p2 = Join-Path $ModelDir $s2
  Say "Downloading Qwen4-35B-A3B $QuantFinal (2 shards, resumable)..."
  Invoke-ResumableDownload "$HfEndpoint/$Qwen4Repo/resolve/main/$QuantFinal/$s1" $p1
  Ok "Shard 1 ready: $p1"
  Invoke-ResumableDownload "$HfEndpoint/$Qwen4Repo/resolve/main/$QuantFinal/$s2" $p2
  Ok "Shard 2 ready (Engram table): $p2"
  if ($Uncensored -eq "on") {
    $loraDir  = Join-Path $ModelDir "lora"
    New-Item -ItemType Directory -Force -Path $loraDir | Out-Null
    $loraPath = Join-Path $loraDir "Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
    if (-not (Test-Path $loraPath)) {
      Say "Downloading Heretic-v3 Uncensored LoRA (~190 MB)..."
      Invoke-ResumableDownload "$HfEndpoint/$HereticRel" $loraPath
    }
    Ok "Heretic-v3 LoRA ready: $loraPath"
  }
}

if ($InstallBoth) {
  if ($ModelId -eq "qwen4") {
    $bothInkQ = if ($env:QUANT_INKLING) { $env:QUANT_INKLING } else { $InkAutoQ }
    $bothInkDir = Join-Path $ModelsRoot "Inkling-2-Mini-Uncensored-$bothInkQ"
    New-Item -ItemType Directory -Force -Path $bothInkDir | Out-Null
    $bothInkName = "Inkling-2-Mini-Uncensored-$bothInkQ.gguf"
    $bothInkPath = Join-Path $bothInkDir $bothInkName
    Say "Downloading companion model Inkling-2-Mini-Uncensored ($bothInkQ)..."
    Invoke-ResumableDownload "$HfEndpoint/$InklingRepo/resolve/main/$bothInkName" $bothInkPath
    try { Invoke-ResumableDownload "$HfEndpoint/$InklingRepo/resolve/main/$InklingDspark" (Join-Path $bothInkDir $InklingDspark) } catch {}
    Ok "Companion model ready: $bothInkPath"
  } else {
    $bothQ4Q = if ($env:QUANT_QWEN4) { $env:QUANT_QWEN4 } else { $Q4AutoQ }
    $bothQ4Dir = Join-Path $ModelsRoot "Qwen4-35B-A3B-$bothQ4Q"
    $bothLoraDir = Join-Path $bothQ4Dir "lora"
    New-Item -ItemType Directory -Force -Path $bothQ4Dir, $bothLoraDir | Out-Null
    Say "Downloading companion model Qwen4-35B-A3B ($bothQ4Q, 2 shards + Heretic-v3 LoRA)..."
    foreach ($idx in @("00001", "00002")) {
      $sn = "Qwen4-35B-A3B-$bothQ4Q-$idx-of-00002.gguf"
      Invoke-ResumableDownload "$HfEndpoint/$Qwen4Repo/resolve/main/$bothQ4Q/$sn" (Join-Path $bothQ4Dir $sn)
    }
    try { Invoke-ResumableDownload "$HfEndpoint/$HereticRel" (Join-Path $bothLoraDir "Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf") } catch {}
    Ok "Companion model ready: $bothQ4Dir"
  }
  Ok "Both models installed! Switch anytime with: qwen4 model use qwen4 | qwen4 model use inkling"
}

# 6. Write config.env
$cfgLines = @(
  "MODEL=`"$ModelId`"",
  "QUANT=`"$QuantFinal`"",
  "MODEL_DIR=`"$ModelDir`"",
  "MODEL_FILE=`"$ModelFile`"",
  "MMPROJ_FILE=`"$MmprojFile`"",
  "DSPARK_FILE=`"$DsparkFile`"",
  "LLAMA_BIN=`"$LlamaExe`"",
  "HOST=`"$HostAddr`"",
  "PORT=`"$Port`"",
  "CONTEXT=`"$Context`"",
  "NGL=`"$Ngl`"",
  "SLOTS=`"$Slots`"",
  "MTP=`"$Mtp`"",
  "MTP_MAX=`"$MtpMax`"",
  "LAZY_MODE=`"$LazyMode`"",
  "KV_TYPE=`"$KvType`"",
  "KV_TYPE_K=`"$KvTypeK`"",
  "KV_TYPE_V=`"$KvTypeV`"",
  "BATCH_SIZE=`"$BatchSize`"",
  "UBATCH_SIZE=`"$UbatchSize`"",
  "CACHE_REUSE=`"256`"",
  "CTX_CHECKPOINTS=`"$(if ($env:CTX_CHECKPOINTS) { $env:CTX_CHECKPOINTS } elseif ($MemGb -gt 0 -and $MemGb -lt 24) { '2' } else { '' })`"",
  "EXTRA_ARGS=`"$(if ($env:EXTRA_ARGS) { $env:EXTRA_ARGS } elseif ($GpuBackend -eq 'cuda' -and $VramGb -lt 12 -and $ModelId -eq 'qwen4') { '--n-cpu-moe 56' })`"",
  "REASONING_PRESERVE=`"off`"",
  "UNCENSORED=`"$Uncensored`"",
  "ENGINE=`"$(if ($env:ENGINE) { $env:ENGINE } elseif ($script:EnginePicked) { $script:EnginePicked } else { 'turboquant' })`"",
  "LLMTUNING=`"$(if ($env:LLMTUNING) { $env:LLMTUNING } else { 'off' })`"",
  "AUTH_USER=`"$AuthUser`"",
  "AUTH_PASS=`"$AuthPass`"",
  "ALIAS=`"$Alias`""
)
$cfgLines | Set-Content -Path $ConfigFile -Encoding UTF8
Ok "Installed CLI to $CliCmd"
Ok "Saved config to $ConfigFile"

if (-not $env:ENGINE -or $env:ENGINE -eq "turboquant") {
  if ($TurboQuantReady) {
    # Preinstalled before the model download; point the freshly written config
    # at it via qwen4.ps1's own Set-ConfigKv (idempotent, no re-download).
    & $CliPs1 engine turboquant | Out-Null
    if ($env:CONTEXT) { & $CliPs1 context $env:CONTEXT | Out-Null }
    if ($env:KV_TYPE -or $env:KV_TYPE_K -or $env:KV_TYPE_V) { & $CliPs1 kv $KvTypeK $KvTypeV | Out-Null }
    Ok "TurboQuant+ engine active: $TurboQuantExe"
  } else {
    Say "Configuring TurboQuant+ llama-server engine (default; switch anytime with 'qwen4 engine default')..."
    try {
      & $CliPs1 engine turboquant
      if ($LASTEXITCODE -ne 0) {
        Warn "Prebuilt TurboQuant+ release unavailable right now -- falling back to stock llama-server."
        & $CliPs1 engine default | Out-Null
      }
    } catch {
      Warn "Prebuilt TurboQuant+ release unavailable right now -- falling back to stock llama-server."
      & $CliPs1 engine default | Out-Null
    }
  }
}

# Engine install happens AFTER model download in section 6b below (context/KV
# overrides need the final config), but the binary itself is preinstalled here
# so a cancelled model download doesn't leave the user without TurboQuant.

if ($NoStart.IsPresent -or $env:NO_START -eq "1") {
  Write-Host ""
  Say "Installation complete! Start anytime with: qwen4 start -d"
  exit 0
}

Write-Host ""
& $CliPs1 start -d
Write-Host ""
if ($AuthUser -and $AuthPass) {
  Say "API Credentials (saved to $ConfigFile):"
  Write-Host "  OpenAI API Key: ${AuthUser}:${AuthPass}"
}
Say "All set! Quick commands (open a new terminal if 'qwen4' is not yet on PATH):"
Write-Host "  qwen4 status                  # check server health & active model"
Write-Host "  qwen4 model list              # browse Standard (16-32GB), Workstation (32-128GB) & Mega (256-512GB+) models w/ HW checks"
Write-Host "  qwen4 bench                   # run quick tok/s benchmark"
Write-Host "  qwen4 stop                    # stop background server"
Write-Host "  qwen4 uninstall               # remove CLI & config (or run uninstall.ps1)"
