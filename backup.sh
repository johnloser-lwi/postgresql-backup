#!/bin/bash
#
# PostgreSQL backup script for macOS / Linux.
# Compatible with the bash 3.2 that ships with macOS.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/backup.conf"

CONFIG_KEYS="PG_BIN PG_HOST PG_PORT PG_USER PG_PASSWORD DATABASES BACKUP_DIR VERSIONS_TO_KEEP BACKUP_FORMAT BACKUP_EXT"
REQUIRED_KEYS="PG_BIN PG_HOST PG_PORT PG_USER DATABASES BACKUP_DIR VERSIONS_TO_KEEP BACKUP_FORMAT BACKUP_EXT"

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Config file not found: $CONFIG_FILE" >&2
    exit 1
fi

# Load config as plain KEY=VALUE lines (same format as backup.bat; the file
# is parsed, not executed). Quotes around values are optional.
for key in $CONFIG_KEYS; do
    eval "$key=''"
done
while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
    key="${line%%=*}"
    value="${line#*=}"
    key="$(printf '%s' "$key" | tr -d '[:space:]')"
    if [[ "$value" == \"*\" || "$value" == \'*\' ]]; then
        value="${value:1:${#value}-2}"
    fi
    case " $CONFIG_KEYS " in
        *" $key "*) printf -v "$key" '%s' "$value" ;;
        *) echo "WARNING: Unknown config key '$key' ignored" >&2 ;;
    esac
done < "$CONFIG_FILE"

# Validate required config values (PG_PASSWORD may be empty for trust auth)
for var in $REQUIRED_KEYS; do
    if [[ -z "${!var}" ]]; then
        echo "ERROR: '$var' is not set in $CONFIG_FILE" >&2
        exit 1
    fi
done
if ! [[ "$VERSIONS_TO_KEEP" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: VERSIONS_TO_KEEP must be a positive number" >&2
    exit 1
fi

PG_DUMP="${PG_BIN%/}/pg_dump"
if [[ ! -x "$PG_DUMP" ]]; then
    echo "ERROR: pg_dump not found at $PG_DUMP" >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"

if [[ -n "$PG_PASSWORD" ]]; then
    export PGPASSWORD="$PG_PASSWORD"
fi

# Dump to a local temp folder first so a half-written file never lands in
# the backup folder (or gets picked up by a cloud sync client).
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pgbackup.XXXXXX")"
trap 'rm -rf "$WORK_DIR"; unset PGPASSWORD' EXIT

DATE="$(date +%Y-%m-%d_%H%M%S)"
ERRORS=0

echo "=== PostgreSQL backup started $(date '+%Y-%m-%d %H:%M:%S') ==="

for DB in $DATABASES; do
    NAME="${DATE}_${DB}${BACKUP_EXT}"
    TMP_FILE="${WORK_DIR}/${NAME}"

    echo "Backing up database '$DB' -> $NAME"

    if "$PG_DUMP" \
        --host="$PG_HOST" \
        --port="$PG_PORT" \
        --username="$PG_USER" \
        --no-password \
        --format="$BACKUP_FORMAT" \
        --file="$TMP_FILE" \
        "$DB" \
        && mv "$TMP_FILE" "${BACKUP_DIR}/${NAME}"; then
        echo "  Done."
    else
        echo "  ERROR: backup failed for '$DB'" >&2
        rm -f "$TMP_FILE" "${BACKUP_DIR}/${NAME}"
        ERRORS=$((ERRORS + 1))
        continue
    fi

    # Rotate: keep only the N most recent backups for this database.
    # File names start with a sortable timestamp, so sort by name (newest first).
    COUNT=0
    while IFS= read -r OLD; do
        COUNT=$((COUNT + 1))
        if [[ $COUNT -gt $VERSIONS_TO_KEEP ]]; then
            echo "  Removing old backup: $OLD"
            rm -f "${BACKUP_DIR}/${OLD}"
        fi
    done < <(
        cd "$BACKUP_DIR" &&
        for f in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9][0-9][0-9][0-9][0-9]_"${DB}${BACKUP_EXT}"; do
            [[ -f "$f" ]] && printf '%s\n' "$f"
        done | sort -r
    )
done

if [[ $ERRORS -gt 0 ]]; then
    echo "Backup completed with $ERRORS error(s)." >&2
    exit 1
fi

echo "All backups completed successfully."
