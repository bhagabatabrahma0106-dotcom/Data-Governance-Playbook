# Rebuild The-Data-Governance-Playbook.pdf from index.html using headless Chrome.
# Usage: powershell -ExecutionPolicy Bypass -File .\build-pdf.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$pdf = Join-Path $root 'The-Data-Governance-Playbook.pdf'
$html = (New-Object System.Uri (Join-Path $root 'index.html')).AbsoluteUri

$chrome = @(
  'C:\Program Files\Google\Chrome\Application\chrome.exe',
  'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
  'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
  'C:\Program Files\Microsoft\Edge\Application\msedge.exe'
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $chrome) {
  throw 'Chrome or Edge was not found. Install one, or print index.html manually with Ctrl+P.'
}

$profile = Join-Path $env:TEMP ('dgp-print-' + [guid]::NewGuid().ToString('N'))
Write-Host "Rendering $html"
Write-Host "Using $chrome"

$args = @(
  '--headless=new',
  '--disable-gpu',
  '--no-sandbox',
  "--user-data-dir=$profile",
  '--no-pdf-header-footer',
  '--run-all-compositor-stages-before-draw',
  '--virtual-time-budget=25000',
  "--print-to-pdf=`"$pdf`"",
  $html
)

$p = Start-Process -FilePath $chrome -ArgumentList $args -PassThru -Wait
if ($p.ExitCode -ne 0 -or -not (Test-Path $pdf)) {
  throw "PDF generation failed (exit $($p.ExitCode))."
}

# Add navigation bookmarks and document metadata when Python + PyMuPDF are available.
$outline = Join-Path $root 'tools\add-pdf-outline.py'
$python = Get-Command python -ErrorAction SilentlyContinue
if ((Test-Path $outline) -and $python) {
  try {
    & $python.Source $outline $pdf
    if ($LASTEXITCODE -ne 0) { Write-Warning 'PDF created, but bookmarks could not be added.' }
  } catch {
    Write-Warning 'PDF created, but bookmarks could not be added.'
  }
} else {
  Write-Warning 'PDF created without bookmarks (install Python + PyMuPDF to add them).'
}

Get-Item $pdf | Select-Object FullName, Length, LastWriteTime
