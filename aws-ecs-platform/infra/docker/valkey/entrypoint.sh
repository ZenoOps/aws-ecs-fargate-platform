#!/bin/sh
set -eu
umask 077
: "${REDIS_PASSWORD:?Missing Valkey password}"
: "${VALKEY_MAXMEMORY_MB:?Missing Valkey memory ceiling}"
case "$REDIS_PASSWORD" in *[!a-zA-Z0-9_-]*) echo 'Invalid password encoding' >&2; exit 1;; esac
case "$VALKEY_MAXMEMORY_MB" in *[!0-9]*) echo 'Invalid memory ceiling' >&2; exit 1;; esac
cat > /tmp/platform-valkey.conf <<EOF
bind 0.0.0.0
port 6379
protected-mode yes
requirepass "$REDIS_PASSWORD"
dir /data
appendonly yes
appendfsync everysec
maxmemory ${VALKEY_MAXMEMORY_MB}mb
maxmemory-policy noeviction
EOF
exec flock -n /data/.platform-writer.lock valkey-server /tmp/platform-valkey.conf
