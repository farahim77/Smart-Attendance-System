# One-time: creates the app login role and the three databases
# (main, test, demo) using the passwords in backend\.env.
# Safe to re-run: existing role/databases are left alone.
. "$PSScriptRoot\_env.ps1"
$ErrorActionPreference = 'Stop'

$cfg = Read-DotEnv
if ($cfg['DATABASE_URL'] -notmatch '://([^:]+):([^@]+)@') { throw 'Cannot parse DATABASE_URL' }
$appUser = $Matches[1]
$appPassword = $Matches[2]

$env:PGPASSWORD = $cfg['POSTGRES_SUPERUSER_PASSWORD']
try {
    function Invoke-Psql([string]$sql, [string]$db = 'postgres') {
        & "$PgBin\psql.exe" -h localhost -U postgres -d $db -v ON_ERROR_STOP=1 -tA -c $sql
        if ($LASTEXITCODE -ne 0) { throw "psql failed: $sql" }
    }

    $exists = Invoke-Psql "SELECT 1 FROM pg_roles WHERE rolname = '$appUser'"
    if (-not $exists) {
        # Password goes through a psql variable so it never appears in logs.
        $sql = "CREATE ROLE $appUser LOGIN PASSWORD :'pw'"
        $sql | & "$PgBin\psql.exe" -h localhost -U postgres -d postgres -v ON_ERROR_STOP=1 -v "pw=$appPassword" -q
        if ($LASTEXITCODE -ne 0) { throw 'Could not create role' }
        Write-Host "Created role $appUser"
    }

    foreach ($db in 'smart_attendance', 'smart_attendance_test', 'smart_attendance_demo') {
        $dbExists = Invoke-Psql "SELECT 1 FROM pg_database WHERE datname = '$db'"
        if (-not $dbExists) {
            Invoke-Psql "CREATE DATABASE $db OWNER $appUser ENCODING 'UTF8' TEMPLATE template0"
            Write-Host "Created database $db"
        } else {
            Write-Host "Database $db already exists"
        }
        Invoke-Psql "REVOKE ALL ON DATABASE $db FROM PUBLIC"
        Invoke-Psql "ALTER SCHEMA public OWNER TO $appUser" $db
    }
} finally {
    Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
}
