# Stops the local PostgreSQL server.
. "$PSScriptRoot\_env.ps1"
& "$PgBin\pg_ctl.exe" -D $PgData stop -m fast
