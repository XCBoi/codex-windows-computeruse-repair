param(
  [switch]$VerifyOnly,
  [string[]]$CuratedPlugins = @("github", "notion")
)

$ErrorActionPreference = "Stop"

$CodexHome = Join-Path $env:USERPROFILE ".codex"
$ConfigPath = Join-Path $CodexHome "config.toml"
$BackupRoot = Join-Path $CodexHome "backups"
$Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$BackupDir = Join-Path $BackupRoot "runtime-repair-$Timestamp"

function Write-Step {
  param([string]$Message)
  Write-Host "[codex-runtime-repair] $Message"
}

function Get-NewestFile {
  param([string]$Root, [string]$Name)
  if (-not (Test-Path -LiteralPath $Root)) { return $null }
  Get-ChildItem -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer -and $_.Name -ieq $Name } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
}

function Get-PluginRoot {
  param(
    [string]$Marketplace,
    [string]$Plugin,
    [string]$RequiredRelativePath
  )

  $bases = @()
  $bases += Join-Path $CodexHome "plugins\cache\$Marketplace\$Plugin"

  if ($Marketplace -eq "openai-bundled") {
    $bases += Join-Path $CodexHome ".tmp\bundled-marketplaces\openai-bundled\plugins\$Plugin"
  } elseif ($Marketplace -eq "openai-primary-runtime") {
    $bases += Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\plugins\openai-primary-runtime\plugins\$Plugin"
  } elseif ($Marketplace -eq "openai-curated") {
    $bases += Join-Path $CodexHome ".tmp\plugins\plugins\$Plugin"
  }

  foreach ($singleRoot in $bases) {
    $requiredAtRoot = Join-Path $singleRoot $RequiredRelativePath
    if (Test-Path -LiteralPath $requiredAtRoot) {
      return $singleRoot
    }
  }

  foreach ($base in $bases) {
    if (-not (Test-Path -LiteralPath $base)) { continue }

    $candidates = Get-ChildItem -LiteralPath $base -Directory -Force |
      Sort-Object @{ Expression = { if ($_.Name -eq "latest") { 1 } else { 0 } } }, LastWriteTime -Descending

    foreach ($candidate in $candidates) {
      $required = Join-Path $candidate.FullName $RequiredRelativePath
      if (Test-Path -LiteralPath $required) {
        return $candidate.FullName
      }
    }
  }

  return $null
}

function Get-Sha256Lower {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Remove-NodeReplBlocks {
  param([string]$Text)

  $textWithoutEnv = [regex]::Replace(
    $Text,
    "(?ms)^\[mcp_servers\.node_repl\.env\]\r?\n.*?(?=^\[|\z)",
    ""
  )

  return [regex]::Replace(
    $textWithoutEnv,
    "(?ms)^\[mcp_servers\.node_repl\]\r?\n.*?(?=^\[|\z)",
    ""
  ).TrimEnd()
}

function Set-PluginEnabledBlock {
  param([string]$Text, [string]$Selector)

  $sectionPattern = '(?ms)^\[plugins\."' + [regex]::Escape($Selector) + '"\]\r?\n.*?(?=^\[|\z)'
  $withoutSection = [regex]::Replace($Text, $sectionPattern, "").TrimEnd()

  return $withoutSection + "`r`n`r`n[plugins.`"$Selector`"]`r`nenabled = true"
}

function Invoke-CodexPluginAdd {
  param([string]$PluginSelector)

  $cmd = Get-Command codex -ErrorAction SilentlyContinue
  if (-not $cmd) {
    Write-Step "codex command not found; skip plugin add $PluginSelector"
    return
  }

  Write-Step "ensuring plugin $PluginSelector"
  try {
    $output = & codex plugin add $PluginSelector 2>&1
  } catch {
    Write-Step "plugin add $PluginSelector failed: $($_.Exception.Message)"
    return
  }

  if ($LASTEXITCODE -ne 0) {
    Write-Step "plugin add $PluginSelector failed: $($output -join ' ')"
  } else {
    Write-Step "plugin add $PluginSelector ok"
  }
}

if (-not (Test-Path -LiteralPath $ConfigPath)) {
  throw "Missing config.toml at $ConfigPath"
}

$openaiBin = Join-Path $env:LOCALAPPDATA "OpenAI\Codex\bin"
$nodeRepl = Get-NewestFile -Root $openaiBin -Name "node_repl.exe"
$nodeExe = Get-NewestFile -Root $openaiBin -Name "node.exe"
$codexExe = Get-NewestFile -Root $openaiBin -Name "codex.exe"

if (-not $nodeRepl -or -not $nodeExe -or -not $codexExe) {
  throw "Could not find node_repl.exe, node.exe, and codex.exe under $openaiBin"
}

$browserRoot = Get-PluginRoot -Marketplace "openai-bundled" -Plugin "browser" -RequiredRelativePath "scripts\browser-client.mjs"
$chromeRoot = Get-PluginRoot -Marketplace "openai-bundled" -Plugin "chrome" -RequiredRelativePath "scripts\browser-client.mjs"
$computerRoot = Get-PluginRoot -Marketplace "openai-bundled" -Plugin "computer-use" -RequiredRelativePath "scripts\computer-use-client.mjs"

if (-not $browserRoot) { throw "Missing browser plugin client in openai-bundled cache or marketplace source" }
if (-not $computerRoot) { throw "Missing computer-use plugin client in openai-bundled cache or marketplace source" }

$hashes = @()
$hashes += Get-Sha256Lower (Join-Path $browserRoot "scripts\browser-client.mjs")
if ($chromeRoot) { $hashes += Get-Sha256Lower (Join-Path $chromeRoot "scripts\browser-client.mjs") }
$hashes += Get-Sha256Lower (Join-Path $computerRoot "scripts\computer-use-client.mjs")
$hashes = $hashes | Where-Object { $_ } | Select-Object -Unique

if ($VerifyOnly) {
  Write-Step "VerifyOnly"
  Write-Step "node_repl: $($nodeRepl.FullName)"
  Write-Step "node: $($nodeExe.FullName)"
  Write-Step "codex: $($codexExe.FullName)"
  Write-Step "browser root: $browserRoot"
  Write-Step "chrome root: $chromeRoot"
  Write-Step "computer-use root: $computerRoot"
  Write-Step "trusted hashes: $($hashes -join ',')"
  & codex doctor
  & codex plugin list
  exit 0
}

New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
Copy-Item -LiteralPath $ConfigPath -Destination (Join-Path $BackupDir "config.toml.before") -Force
Write-Step "backup: $BackupDir"

$partialDirs = Get-ChildItem -LiteralPath (Join-Path $CodexHome "plugins\cache\openai-bundled") -Directory -Force -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -like "plugin-install-*" }

foreach ($dir in $partialDirs) {
  $target = Join-Path $BackupDir $dir.Name
  try {
    Move-Item -LiteralPath $dir.FullName -Destination $target -Force
    Write-Step "moved partial cache $($dir.Name)"
  } catch {
    Write-Step "could not move partial cache $($dir.Name): $($_.Exception.Message)"
  }
}

$chromeBase = Join-Path $CodexHome "plugins\cache\openai-bundled\chrome"
$chromeLatest = Join-Path $chromeBase "latest"
if (Test-Path -LiteralPath (Join-Path $chromeLatest ".codex-plugin\plugin.json")) {
  Get-ChildItem -LiteralPath $chromeBase -Directory -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne "latest" } |
    ForEach-Object {
      $pluginJson = Join-Path $_.FullName ".codex-plugin\plugin.json"
      if (-not (Test-Path -LiteralPath $pluginJson)) {
        foreach ($item in @(".codex-plugin", "assets", "docs", "scripts", "skills")) {
          $src = Join-Path $chromeLatest $item
          $dst = Join-Path $_.FullName $item
          if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
          }
        }
        Write-Step "repaired incomplete chrome cache $($_.Name)"
      }
    }
}

$configText = Get-Content -LiteralPath $ConfigPath -Raw
$configText = Remove-NodeReplBlocks $configText
foreach ($selector in @("browser@openai-bundled", "chrome@openai-bundled", "computer-use@openai-bundled")) {
  $configText = Set-PluginEnabledBlock -Text $configText -Selector $selector
}

$hashLine = $hashes -join ","
$nodeReplBlock = @"

[mcp_servers.node_repl]
args = []
command = '$($nodeRepl.FullName)'
startup_timeout_sec = 120

[mcp_servers.node_repl.env]
NODE_REPL_NATIVE_PIPE_CONNECT_TIMEOUT_MS = "1000"
NODE_REPL_NODE_MODULE_DIRS = ""
NODE_REPL_NODE_PATH = '$($nodeExe.FullName)'
NODE_REPL_TRUSTED_CODE_PATHS = '$CodexHome'
CODEX_HOME = '$CodexHome'
NODE_REPL_TRUSTED_BROWSER_CLIENT_SHA256S = "$hashLine"
BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"
NODE_REPL_INSTRUCTIONS_USE_CASE_BROWSER = "Control the in-app browser in conjunction with the Browser Plugin."
NODE_REPL_INSTRUCTIONS_USE_CASE_CHROME = "Control the Chrome browser in conjunction with the Chrome Plugin. Prefer this method of controlling Chrome over alternatives (such as Computer Use) unless the user explicitly mentions an alternative."
BROWSER_USE_CODEX_APP_BUILD_FLAVOR = "prod"
CODEX_CLI_PATH = '$($codexExe.FullName)'
"@

Set-Content -LiteralPath $ConfigPath -Value ($configText + $nodeReplBlock + "`r`n") -Encoding UTF8
Write-Step "wrote node_repl MCP config"

foreach ($plugin in $CuratedPlugins) {
  if ($plugin -and $plugin.Trim()) {
    Invoke-CodexPluginAdd "$($plugin.Trim())@openai-curated"
  }
}

Write-Step "verification"
& codex doctor
& codex plugin list

Write-Step "done. Fully restart Codex/Codex++ so the settings UI reloads capability state."
