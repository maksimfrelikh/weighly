#!/usr/bin/env bash
# refresh-images.sh — nightly: rebuild when a runtime base image moved, follow postgres minor
# releases, roll back to the previous images if the app does not come back healthy.
# Usage: ./scripts/refresh-images.sh   (FORCE=1 rebuilds even when nothing moved)
set -euo pipefail

cd "$(dirname "$0")/.."
PROJECT="${COMPOSE_PROJECT_NAME:-$(basename "$PWD")}"
COMPOSE=(docker compose -f docker-compose.yml --env-file .env -p "$PROJECT")
BACKUP_DIR="$HOME/backups/scale-admin"
HEALTH_URLS=("${HEALTH_URL:-https://weighly.frelikh.dev/api/health}" "https://weighly.frelikh.dev/")
FORCE="${FORCE:-0}"

log() { echo "[refresh-images] $(date -Is) $*"; }
trap 'log "result=FAILED at line $LINENO"' ERR

layers() { docker image inspect -f '{{range .RootFS.Layers}}{{.}} {{end}}' "$1"; }

healthy() {
  local attempt url ok
  for attempt in $(seq 12); do
    ok=1
    for url in "${HEALTH_URLS[@]}"; do
      [ "$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$url" || true)" = 200 ] || ok=0
    done
    [ "$ok" = 1 ] && return 0
    [ "$attempt" -lt 12 ] && sleep 5
  done
  return 1
}

stale=0
for svc in backend frontend; do
  base="$(awk 'toupper($1) == "FROM" { b = $2 } END { print b }' "$svc/Dockerfile")"
  docker pull -q "$base" >/dev/null
  case "$(layers "$PROJECT-$svc")" in
    "$(layers "$base")"*) ;;
    *) stale=1; log "$svc: $base moved" ;;
  esac
done

pg_image="$(docker inspect -f '{{.Config.Image}}' scale-admin-postgres)"
pg_running="$(docker inspect -f '{{.Image}}' scale-admin-postgres)"
"${COMPOSE[@]}" pull -q postgres
pg_latest="$(docker image inspect -f '{{.Id}}' "$pg_image")"

if [ "$stale" = 0 ] && [ "$FORCE" = 0 ] && [ "$pg_running" = "$pg_latest" ]; then
  log "result=ok up to date"
  exit 0
fi

for svc in backend frontend; do
  docker tag "$PROJECT-$svc:latest" "$PROJECT-$svc:previous"
done

if [ "$pg_running" != "$pg_latest" ]; then
  mkdir -p "$BACKUP_DIR"
  docker exec scale-admin-postgres pg_dump -U scale_admin scale_admin \
    | gzip > "$BACKUP_DIR/scale-admin-prod-pre-refresh-$(date +%Y%m%d-%H%M%S).sql.gz"
  log "postgres: $pg_image moved, database dumped"
fi

if [ "$stale" = 1 ] || [ "$FORCE" = 1 ]; then
  BUILD_SHA="$(git rev-parse --short HEAD)" BUILT_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "${COMPOSE[@]}" build -q
fi
"${COMPOSE[@]}" up -d

if healthy; then
  log "result=ok refreshed"
  exit 0
fi

log "unhealthy after refresh, rolling back"
for svc in backend frontend; do
  docker tag "$PROJECT-$svc:previous" "$PROJECT-$svc:latest"
done
docker tag "$pg_running" "$pg_image"
"${COMPOSE[@]}" up -d
if healthy; then
  log "result=FAILED, rolled back and healthy again"
else
  log "result=FAILED, rolled back and STILL UNHEALTHY"
fi
exit 1
