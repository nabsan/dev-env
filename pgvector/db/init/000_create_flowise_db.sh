#!/usr/bin/env bash
set -e

if [ -z "${FLOWISE_DB_NAME:-}" ] || [ "$FLOWISE_DB_NAME" = "$POSTGRES_DB" ]; then
  exit 0
fi

if psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -tAc "SELECT 1 FROM pg_database WHERE datname = '$FLOWISE_DB_NAME'" | grep -q 1; then
  echo "Database '$FLOWISE_DB_NAME' already exists"
else
  echo "Creating database '$FLOWISE_DB_NAME'"
  createdb --username "$POSTGRES_USER" "$FLOWISE_DB_NAME"
fi
