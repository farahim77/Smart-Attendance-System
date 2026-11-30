# Shared helper: reads backend\.env into a hashtable (values are never printed).
$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root 'backend'
$PgBin = 'C:\dev\pgsql\bin'
$PgData = 'C:\dev\pgsql-data'

function Read-DotEnv {
    $values = @{}
    $path = Join-Path $Backend '.env'
    if (-not (Test-Path $path)) { throw "Missing $path - copy backend\.env.example to backend\.env first." }
    foreach ($line in Get-Content $path) {
        if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
        $key, $value = $line -split '=', 2
        $values[$key.Trim()] = $value.Trim()
    }
    return $values
}
