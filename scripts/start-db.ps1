# Starts the local PostgreSQL server (localhost only). Run after each reboot.
. "$PSScriptRoot\_env.ps1"

if (Get-NetTCPConnection -LocalPort 5432 -State Listen -ErrorAction SilentlyContinue) {
    Write-Host 'PostgreSQL is already running on port 5432.'
    return
}
Start-Process -FilePath "$PgBin\pg_ctl.exe" `
    -ArgumentList @('-D', $PgData, '-l', "$PgData\server.log", 'start') `
    -WindowStyle Hidden -Wait
Start-Sleep -Seconds 2
if (Get-NetTCPConnection -LocalPort 5432 -State Listen -ErrorAction SilentlyContinue) {
    Write-Host 'PostgreSQL started on localhost:5432.'
} else {
    Write-Host "PostgreSQL did not start. See $PgData\server.log"
}
