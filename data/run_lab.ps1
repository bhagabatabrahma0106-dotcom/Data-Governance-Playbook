# Run the Kestrel & Co. lab from a clean database.
# Requirements: SQL Server 2019+ (or Docker), sqlcmd, Python 3.11+.
# Usage:
#   $env:KESTREL_SQL = "mssql+pyodbc://localhost/KestrelGovernance?driver=ODBC+Driver+18+for+SQL+Server&trusted_connection=yes&TrustServerCertificate=yes"
#   powershell -ExecutionPolicy Bypass -File .\run_lab.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$server = if ($env:KESTREL_SQL_SERVER) { $env:KESTREL_SQL_SERVER } else { 'localhost' }
$sqlcmd = Get-Command sqlcmd -ErrorAction SilentlyContinue
if (-not $sqlcmd) { throw 'sqlcmd was not found. Install the SQL Server command-line tools or run the scripts in Azure Data Studio.' }

function Invoke-SqlFile([string]$file) {
    Write-Host "==> $file"
    & $sqlcmd.Source -S $server -E -b -i (Join-Path $root $file)
    if ($LASTEXITCODE -ne 0) { throw "SQL failed: $file" }
}

Invoke-SqlFile 'sql/00_create_database.sql'
Invoke-SqlFile 'sql/01_staging.sql'

Write-Host '==> python python/load_kestrel.py'
Push-Location $root
try {
    python python/load_kestrel.py
    if ($LASTEXITCODE -ne 0) { throw 'Python loader failed.' }
} finally {
    Pop-Location
}

Invoke-SqlFile 'sql/02_typed_landing.sql'
Invoke-SqlFile 'sql/03_profile.sql'
Invoke-SqlFile 'sql/04_quality.sql'
Invoke-SqlFile 'sql/05_master_data.sql'
Invoke-SqlFile 'sql/06_governance.sql'
Invoke-SqlFile 'sql/07_marts.sql'
Invoke-SqlFile 'sql/08_ai.sql'

Write-Host ''
Write-Host 'Lab complete. Open the queries in sql/07_marts.sql and sql/08_ai.sql for the certified numbers.'
