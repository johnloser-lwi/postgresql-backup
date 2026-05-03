#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/backup.conf"

# Load config
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Config file not found: $CONFIG_FILE" >&2
    exit 1
fi
# shellcheck source=backup.conf
source "$CONFIG_FILE"

# Validate required config values
for var in PG_BIN PG_HOST PG_PORT PG_USER PG_PASSWORD DATABASES BACKUP_DIR VERSIONS_TO_KEEP BACKUP_FORMAT BACKUP_EXT; do
    if [[ -z "${!var:-}" ]]; then
        echo "ERROR: '$var' is not set in $CONFIG_FILE" >&2
        exit 1
    fi
done

# Create backup directory if it doesn't exist
mkdir -p "$BACKUP_DIR"

# Export password so pg_dump doesn't prompt
export PGPASSWORD="$PG_PASSWORD"

DATE="$(date +%Y-%m-%d_%H%M%S)"
ERRORS=0

for DB in $DATABASES; do
    BACKUP_FILE="${BACKUP_DIR}/${DATE}_${DB}${BACKUP_EXT}"

    echo "Backing up database '$DB' -> $(basename "$BACKUP_FILE")"

    if "${PG_BIN}/pg_dump" \
        --host="$PG_HOST" \
        --port="$PG_PORT" \
        --username="$PG_USER" \
        --format="$BACKUP_FORMAT" \
        --file="$BACKUP_FILE" \
        "$DB"; then
        echo "  Done."
    else
        echo "  ERROR: pg_dump failed for '$DB'" >&2
        rm -f "$BACKUP_FILE"
        ERRORS=$((ERRORS + 1))
        continue
    fi

    # Rotate old backups: keep only the N most recent for this database
    mapfile -t OLD_BACKUPS < <(
        ls -1t "${BACKUP_DIR}"/*_${DB}${BACKUP_EXT} 2>/dev/null | tail -n +$((VERSIONS_TO_KEEP + 1))
    )

    for OLD in "${OLD_BACKUPS[@]}"; do
        echo "  Removing old backup: $(basename "$OLD")"
        rm -f "$OLD"
    done
done

unset PGPASSWORD

if [[ $ERRORS -gt 0 ]]; then
    echo "Backup completed with $ERRORS error(s)." >&2
    exit 1
fi

echo "All backups completed successfully."
