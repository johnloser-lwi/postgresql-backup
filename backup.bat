@echo off
setlocal enabledelayedexpansion

set "SCRIPT_DIR=%~dp0"
set "CONFIG_FILE=%SCRIPT_DIR%backup.conf"

if not exist "%CONFIG_FILE%" (
    echo ERROR: Config file not found: %CONFIG_FILE%
    exit /b 1
)

REM Load config - lines starting with # are skipped (eol=#)
for /f "usebackq eol=# tokens=1,* delims==" %%a in ("%CONFIG_FILE%") do (
    if not "%%a"=="" set "%%a=%%b"
)

REM Validate required settings
set "MISSING="
for %%v in (PG_BIN PG_HOST PG_PORT PG_USER PG_PASSWORD DATABASES BACKUP_DIR VERSIONS_TO_KEEP BACKUP_FORMAT BACKUP_EXT) do (
    if not defined %%v set "MISSING=!MISSING! %%v"
)
if defined MISSING (
    echo ERROR: Missing config values:%MISSING%
    exit /b 1
)

REM Create backup directory if needed
if not exist "%BACKUP_DIR%\" mkdir "%BACKUP_DIR%"

REM Set password env var so pg_dump doesn't prompt
set "PGPASSWORD=%PG_PASSWORD%"

REM Get timestamp (PowerShell gives a locale-independent result)
for /f %%d in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd_HHmmss"') do set "DATE_STAMP=%%d"

set "ERRORS=0"

for %%D in (%DATABASES%) do (
    set "BACKUP_FILE=%BACKUP_DIR%\%DATE_STAMP%_%%D%BACKUP_EXT%"
    echo Backing up database '%%D' -^> %DATE_STAMP%_%%D%BACKUP_EXT%

    "%PG_BIN%\pg_dump.exe" ^
        --host="%PG_HOST%" ^
        --port="%PG_PORT%" ^
        --username="%PG_USER%" ^
        --format="%BACKUP_FORMAT%" ^
        --file="!BACKUP_FILE!" ^
        "%%D"

    if errorlevel 1 (
        echo   ERROR: pg_dump failed for '%%D'
        if exist "!BACKUP_FILE!" del "!BACKUP_FILE!"
        set /a ERRORS+=1
    ) else (
        echo   Done.

        REM Rotate: delete oldest backups beyond VERSIONS_TO_KEEP
        set "COUNT=0"
        for /f "delims=" %%f in ('dir /b /o-d "%BACKUP_DIR%\*_%%D%BACKUP_EXT%" 2^>nul') do (
            set /a COUNT+=1
            if !COUNT! gtr %VERSIONS_TO_KEEP% (
                echo   Removing old backup: %%f
                del "%BACKUP_DIR%\%%f"
            )
        )
    )
)

set "PGPASSWORD="

if !ERRORS! gtr 0 (
    echo Backup completed with !ERRORS! error^(s^).
    exit /b 1
)

echo All backups completed successfully.
endlocal
