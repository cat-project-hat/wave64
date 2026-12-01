# Builds launcher\wave64.exe with the C# compiler that ships with Windows.
#
# No SDK, no NuGet, no network. csc.exe and the WinForms assemblies are part of
# .NET Framework 4.x, which is a Windows component, so this works on a clean
# machine and the resulting exe needs nothing installed either.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\launcher\build.ps1

$ErrorActionPreference = 'Stop'
$here = Split-Path $MyInvocation.MyCommand.Path -Parent

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path $csc)) {
    throw "csc.exe not found. .NET Framework 4.x is required; it is a Windows component, so this usually means a very old or trimmed Windows."
}

$out = Join-Path $here 'wave64.exe'
$src = Join-Path $here 'Wave64.cs'
$ico = Join-Path $here 'wave64.ico'

# The icon is drawn from the same shape the application paints, so it cannot
# drift. Generated rather than committed.
if (-not (Test-Path $ico)) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'make-icon.ps1')
    if (-not (Test-Path $ico)) { throw "make-icon.ps1 did not produce $ico" }
}

# /target:winexe so no console window opens behind the form.
# System.Management is for the memory figures, Microsoft.Win32 registry access
# comes from mscorlib.
$refs = @(
    'System.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll', 'System.Management.dll'
) | ForEach-Object { "/reference:$_" }

Write-Host "Compiling with $(Split-Path $csc -Leaf)..."
& $csc /nologo /target:winexe /optimize+ /warn:4 /win32icon:"$ico" /out:"$out" @refs "$src"
if ($LASTEXITCODE -ne 0) { throw "compile failed (exit $LASTEXITCODE)" }

$size = [math]::Round((Get-Item $out).Length / 1KB, 1)
Write-Host "Built $out ($size KB)" -ForegroundColor Green
Write-Host "It needs profile\launch-wave64.ps1 beside it or one folder up."
