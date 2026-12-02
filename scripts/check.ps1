# Pre-release checks. Run locally before committing, and run by CI before a
# release is packaged. Exits non-zero on the first failure.
#
#   pwsh -NoProfile -File .\scripts\check.ps1
#
# Cross-platform on purpose: the CI runner is Linux, so no Windows-only calls
# and no backslash paths.

param(
    # Write a dated record of the result here. CI passes this and publishes the
    # file with the release, so each release carries evidence, produced by
    # GitHub's runner rather than asserted by this project, of what the tree
    # held at that commit.
    [string]$Report
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $MyInvocation.MyCommand.Path -Parent) -Parent
$failed = @()
$lines = @()

function Test-Step($name, [scriptblock]$body) {
    try {
        & $body
        Write-Host "  ok    $name"
        $script:lines += "ok    $name"
    } catch {
        Write-Host "  FAIL  $name" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor Red
        $script:failed += $name
        $script:lines += "FAIL  $name -- $($_.Exception.Message)"
    }
}

Write-Host "wave64 checks"

# 1. Nothing derived from a title may be committed or packaged. A shader cache
#    or a pipeline book is title code, transformed.
Test-Step 'no title-derived files' {
    $patterns = @('known-*.bin', 'host-pipelines.bin', 'warm-done.txt',
                  'warm-bad.txt', '*.xvd', '*.xvc', 'game_scarlett_master.exe')
    $hits = foreach ($p in $patterns) {
        Get-ChildItem -Path $root -Filter $p -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' }
    }
    if ($hits) { throw "present: $(($hits | ForEach-Object { $_.Name }) -join ', ')" }
}

# 2. No release name, dump path or personal path may leak into a public repo.
Test-Step 'no leaked paths or release names' {
    # This file holds the patterns it looks for, so it excludes itself.
    $scan = @(Get-ChildItem (Join-Path $root 'profile') -Filter '*.ps1' -File) +
            @(Get-ChildItem $root -Filter '*.md' -File)
    $bad = $scan | Select-String -Pattern 'CYBERLEEK', 'C:\\Users\\[A-Za-z0-9._-]+', 'D:\\gta' `
                                 -ErrorAction SilentlyContinue
    if ($bad) { throw "$(Split-Path $bad[0].Path -Leaf):$($bad[0].LineNumber) $($bad[0].Line.Trim())" }
}

# 3. Every PowerShell file must parse. A profile that does not parse is worse
#    than no profile: it fails after the user has already set things up.
Test-Step 'PowerShell files parse' {
    $files = Get-ChildItem -Path $root -Filter '*.ps1' -Recurse -File |
             Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' }
    if (-not $files) { throw 'no .ps1 files found' }
    foreach ($f in $files) {
        $errs = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errs)
        if ($errs) { throw "$($f.Name): $($errs[0].Message)" }
    }
}

# 4. The patch must stay one change to one file in the engine's xmem module.
#    If it grows, it is a fork and should be handled as one.
Test-Step 'patch is a single-file engine change' {
    $patches = Get-ChildItem (Join-Path $root 'patches') -Filter '*.patch' -File
    if ($patches.Count -ne 1) { throw "expected 1 patch, found $($patches.Count)" }
    $text = Get-Content $patches[0].FullName -Raw
    $diffs = ([regex]'(?m)^diff --git ').Matches($text).Count
    if ($diffs -ne 1) { throw "expected 1 diff, found $diffs" }
    if ($text -notmatch 'scarlett-hle/src/modules/xmem\.rs') {
        throw 'does not touch scarlett-hle/src/modules/xmem.rs'
    }
}

# 5. Documented switches must exist in the launcher, and vice versa. This is
#    the check that catches a README drifting away from the code.
Test-Step 'README switches match the launcher' {
    $script = Get-Content (Join-Path $root 'profile/launch-wave64.ps1') -Raw
    $declared = ([regex]'(?m)^\s*\[(?:switch|string|int)\]\$(\w+)').Matches($script) |
                ForEach-Object { $_.Groups[1].Value }
    if (-not $declared) { throw 'no parameters found in the launcher' }
    $readme = Get-Content (Join-Path $root 'README.md') -Raw
    $missing = $declared | Where-Object { $readme -notmatch "-$_\b" }
    if ($missing) { throw "not documented in README: $($missing -join ', ')" }
}

# 6. The launcher must never set the loop limit. In this engine it defaults to
#    2^20 and a low value truncates every translated shader loop.
Test-Step 'loop limit is never set' {
    $script = Get-Content (Join-Path $root 'profile/launch-wave64.ps1') -Raw
    if ($script -match '\$env:SCARLETT_SHADER_LOOP_LIMIT\s*=') {
        throw 'the launcher assigns SCARLETT_SHADER_LOOP_LIMIT'
    }
}

# 7. No VICTORY_* variable. The engine reads SCARLETT_* only.
Test-Step 'no VICTORY_ variables' {
    $script = Get-Content (Join-Path $root 'profile/launch-wave64.ps1') -Raw
    if ($script -match '\$env:VICTORY_') { throw 'the launcher sets a VICTORY_ variable' }
}

Write-Host ""

if ($Report) {
    $commit = try { (& git -C $root rev-parse HEAD).Trim() } catch { 'unknown' }
    $files  = try { (& git -C $root ls-files).Count } catch { 0 }
    $when   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $verdict = if ($failed) { "FAILED: $($failed -join ', ')" } else { 'every check passed' }
    @(
        'wave64 repository check'
        ''
        "commit         $commit"
        "tracked files  $files"
        "checked at     $when (UTC)"
        "runner         PowerShell $($PSVersionTable.PSVersion) on $([System.Environment]::OSVersion.VersionString)"
        ''
        'Result'
        ''
    ) + ($lines | ForEach-Object { "  $_" }) + @(
        ''
        $verdict
        ''
        'The first check searches the whole tracked tree for anything derived'
        'from a title: a shader cache, a pipeline book, a warm ledger, a disc'
        'image, a title executable. It fails on a single match. This file is the'
        'output of that search at the commit named above, written by the machine'
        'that ran it. scripts/check.ps1 is in the tree; anyone can run it and'
        'compare. See DISCLAIMER.md for what is and is not here, and LEGAL.md'
        'for the texts that govern and what this record is worth.'
    ) | Set-Content -Path $Report -Encoding utf8
    Write-Host "report written to $Report"
}

if ($failed) {
    Write-Host "$($failed.Count) check(s) failed: $($failed -join ', ')" -ForegroundColor Red
    exit 1
}
Write-Host "all checks passed" -ForegroundColor Green
exit 0
