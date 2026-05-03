# PostgreSQL Backup

A simple Windows batch script to back up PostgreSQL databases using `pg_dump`.

## Setup

1. Copy the config template and fill in your values:
   ```
   copy backup.conf.example backup.conf
   ```

2. Edit `backup.conf` with your PostgreSQL credentials, database names, and backup destination.

3. Run the script:
   ```
   backup.bat
   ```

## Configuration (`backup.conf`)

| Setting | Description |
|---|---|
| `PG_BIN` | Path to the PostgreSQL `bin` folder (e.g. `C:\Program Files\PostgreSQL\18\bin`) |
| `PG_HOST` | Database host (usually `localhost`) |
| `PG_PORT` | Database port (usually `5432`) |
| `PG_USER` | PostgreSQL user |
| `PG_PASSWORD` | Password for the user |
| `DATABASES` | Space-separated list of database names to back up |
| `BACKUP_DIR` | Folder where backup files are stored (no quotes, even if the path has spaces) |
| `VERSIONS_TO_KEEP` | Number of backups to keep per database — older ones are deleted automatically |
| `BACKUP_FORMAT` | `custom` (recommended, pg_restore compatible), `plain` (SQL text), or `tar` |
| `BACKUP_EXT` | File extension matching the format: `custom` → `.dump`, `plain` → `.sql`, `tar` → `.tar` |

## Backup file naming

Each backup file is named:

```
YYYY-MM-DD_HHMMSS_<database>.<ext>
```

Example: `2026-05-03_020000_mydb.dump`

## Scheduling (Task Scheduler)

To run the backup automatically (e.g. daily at 2:00 AM):

1. Open **Task Scheduler** → Create Basic Task
2. Set trigger: Daily at your preferred time
3. Set action: **Start a program**
   - Program: `cmd.exe`
   - Arguments: `/c "C:\path\to\backup.bat" >> "C:\path\to\backup.log" 2>&1`

## Restoring a backup

For `custom` format backups:
```
pg_restore --host=localhost --port=5432 --username=postgres --dbname=target_db backup.dump
```

For `plain` (SQL) format backups:
```
psql --host=localhost --port=5432 --username=postgres --dbname=target_db -f backup.sql
```
