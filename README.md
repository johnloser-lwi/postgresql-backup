# PostgreSQL Backup

Simple scripts to back up PostgreSQL databases using `pg_dump`:

- `backup.bat` — Windows
- `backup.sh` — macOS / Linux (works with the bash 3.2 that ships with macOS)

Both read the same `backup.conf` format (plain `KEY=VALUE` lines), but the
config is per-machine because the paths differ.

## Setup

1. Copy the config template and fill in your values:
   ```
   copy backup.conf.example backup.conf      (Windows)
   cp backup.conf.example backup.conf        (macOS)
   ```

2. Edit `backup.conf` with your PostgreSQL credentials, database names, and backup destination.

3. Run the script:
   ```
   backup.bat                                (Windows)
   ./backup.sh                               (macOS)
   ```

On macOS, `backup.sh` dumps each database to a local temp folder first and
then moves the finished file into `BACKUP_DIR`, so a cloud sync client (e.g.
Google Drive) never uploads a half-written backup. `PG_PASSWORD` may be left
empty when the server uses trust authentication.

## Configuration (`backup.conf`)

| Setting | Description |
|---|---|
| `PG_BIN` | Path to the PostgreSQL `bin` folder (e.g. `C:\Program Files\PostgreSQL\18\bin`, or `/opt/homebrew/opt/postgresql@18/bin` on macOS with Homebrew) |
| `PG_HOST` | Database host (usually `localhost`) |
| `PG_PORT` | Database port (usually `5432`) |
| `PG_USER` | PostgreSQL user |
| `PG_PASSWORD` | Password for the user (may be empty for `backup.sh` when no password is needed) |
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

## Scheduling (macOS, launchd)

On macOS the backup is scheduled with a **launchd LaunchAgent** (the macOS
equivalent of Task Scheduler). launchd is preferred over cron because it
catches up on a run that was missed while the Mac was asleep.

### 1. Create the LaunchAgent

Save the following as
`~/Library/LaunchAgents/com.john.postgresql-backup.plist` (adjust the script
path, log path and time if yours differ):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.john.postgresql-backup</string>

    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>/Users/john/Projects_Git/postgresql-backup/backup.sh</string>
    </array>

    <!-- Every day at 00:00 -->
    <key>StartCalendarInterval</key>
    <dict>
        <key>Hour</key>
        <integer>0</integer>
        <key>Minute</key>
        <integer>0</integer>
    </dict>

    <key>StandardOutPath</key>
    <string>/Users/john/Library/Logs/postgresql-backup.log</string>
    <key>StandardErrorPath</key>
    <string>/Users/john/Library/Logs/postgresql-backup.log</string>
</dict>
</plist>
```

You can check the file is valid with:

```bash
plutil -lint ~/Library/LaunchAgents/com.john.postgresql-backup.plist
```

### 2. Load it

This registers the job. It stays registered across restarts and logins.

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.john.postgresql-backup.plist
```

### 3. Test it right away

Run the job once now instead of waiting for midnight, then check the log and
the backup folder:

```bash
launchctl kickstart gui/$(id -u)/com.john.postgresql-backup
```

```bash
tail -n 20 ~/Library/Logs/postgresql-backup.log
```

```bash
launchctl print gui/$(id -u)/com.john.postgresql-backup | grep -E 'state|last exit code'
```

A `last exit code` of `0` means the backup succeeded.

**Why testing matters — macOS privacy permissions:** a job started by launchd
in the background may not be allowed to write into protected folders such as
Google Drive (`~/Library/CloudStorage/...`), even if running `./backup.sh`
from Terminal works. If the log shows `Operation not permitted`, give
`/bin/bash` Full Disk Access in **System Settings → Privacy & Security → Full
Disk Access**, then run the `kickstart` command again.

### How it behaves

- **Mac asleep at the scheduled time:** the job runs as soon as the Mac wakes.
- **Mac shut down or user logged out:** that day's backup is skipped. A
  LaunchAgent only runs while you are logged in. (Running without a login
  would need a system-wide LaunchDaemon running as root, which isn't needed
  here.)
- **PostgreSQL:** must be running at backup time. With Homebrew, keep it
  running as a service with `brew services start postgresql@18`.
- **Log file:** every run appends to `~/Library/Logs/postgresql-backup.log`,
  with a timestamped header per run. It's also viewable in Console.app.

### Changing or removing the schedule

After editing the plist, unload and load it again:

```bash
launchctl bootout gui/$(id -u)/com.john.postgresql-backup
```

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.john.postgresql-backup.plist
```

To remove it completely, run the `bootout` command above and delete the
plist file.

## Restoring a backup

For `custom` format backups:
```
pg_restore --host=localhost --port=5432 --username=postgres --dbname=target_db backup.dump
```

For `plain` (SQL) format backups:
```
psql --host=localhost --port=5432 --username=postgres --dbname=target_db -f backup.sql
```
