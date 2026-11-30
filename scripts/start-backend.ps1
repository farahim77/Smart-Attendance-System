# Starts the FastAPI server.
#
#   .\scripts\start-backend.ps1            # real database, this PC only (localhost)
#   .\scripts\start-backend.ps1 -Lan       # reachable from phones on the same Wi-Fi
#   .\scripts\start-backend.ps1 -Demo -Lan # the separate DEMO database
param(
    [switch]$Demo,
    [switch]$Lan,
    [int]$Port = 8000
)
. "$PSScriptRoot\_env.ps1"
$ErrorActionPreference = 'Stop'

& "$PSScriptRoot\start-db.ps1"

$cfg = Read-DotEnv
if ($Demo) {
    # Environment variables override backend\.env for this process only.
    $env:DATABASE_URL = $cfg['DEMO_DATABASE_URL']
    $env:ENVIRONMENT = 'demo'
    Write-Host 'Using the DEMO database (sample data only).'
}

Set-Location $Backend
& .\.venv\Scripts\alembic.exe upgrade head

$bindHost = if ($Lan) { '0.0.0.0' } else { '127.0.0.1' }
if ($Lan) {
    $ip = (Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
        Select-Object -First 1).IPv4Address.IPAddress
    Write-Host "Phones on the same Wi-Fi can use: http://${ip}:$Port"
}
Write-Host "API docs: http://localhost:$Port/docs   (Ctrl+C to stop)"
& .\.venv\Scripts\uvicorn.exe app.main:app --host $bindHost --port $Port
