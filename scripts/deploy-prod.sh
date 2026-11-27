#!/bin/bash
# Production deploy script for scale-admin
# Usage: ./scripts/deploy-prod.sh [deploy|status|logs]
set -euo pipefail

cd "$(dirname "$0")/.."
# The compose project name decides which volumes and network the stack uses. The running
# production stack was created with a plain `docker compose up` in this directory, so its
# project is the directory name (`weighly` on laptop-server) and its data lives in
# `weighly_postgres_data`. A hard-coded "scale-admin" here created a second, EMPTY set of
# volumes and then failed on the container names (2026-10-01). Match compose's own default.
PROJECT="${COMPOSE_PROJECT_NAME:-$(basename "$PWD")}"
COMPOSE_FILES=(-f docker-compose.yml)
ENV_FILE=(--env-file .env)

ACTION="${1:-deploy}"

case "$ACTION" in
  status)
    echo "[deploy-prod] === Production status ==="
    echo ""
    echo "Local main:   $(git log --oneline -1)"
    git fetch origin main >/dev/null 2>&1
    echo "Origin main:  $(git log origin/main --oneline -1)"
    UNCOMMITTED=$(git status --porcelain --untracked-files=no | wc -l)
    echo "Working tree: $UNCOMMITTED uncommitted changes"
    echo "Branch:       $(git rev-parse --abbrev-ref HEAD)"
    echo ""
    echo "Backend container:"
    docker inspect scale-admin-backend --format='  Created: {{.Created}}{{"\n"}}  Status: {{.State.Status}}' 2>/dev/null || echo "  not running"
    echo ""
    echo "Postgres container:"
    docker inspect scale-admin-postgres --format='  Status: {{.State.Status}}' 2>/dev/null || echo "  not running"
    echo ""
    HEALTH=$(curl -s -o /dev/null -w "%{http_code}" https://weighly.frelikh.dev/api/health 2>/dev/null || echo "000")
    echo "Health endpoint: HTTP $HEALTH"
    ;;

  logs)
    SERVICE="${2:-backend}"
    docker compose "${COMPOSE_FILES[@]}" "${ENV_FILE[@]}" -p "$PROJECT" logs -f --tail=100 "$SERVICE"
    ;;

  deploy)
    echo "[deploy-prod] === PRODUCTION DEPLOY ==="
    echo ""

    # 1. Preflight: working tree clean
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
      echo "[deploy-prod] ERROR: working tree has uncommitted changes."
      git status --short --untracked-files=no
      exit 1
    fi

    # 2. Preflight: on main
    BRANCH=$(git rev-parse --abbrev-ref HEAD)
    if [ "$BRANCH" != "main" ]; then
      echo "[deploy-prod] ERROR: not on main branch (on '$BRANCH')."
      exit 1
    fi

    # 3. Fetch
    echo "[deploy-prod] Fetching origin..."
    git fetch origin main

    LOCAL_SHA=$(git rev-parse HEAD)
    ORIGIN_SHA=$(git rev-parse origin/main)
    CURRENT_DEPLOYED=$(docker inspect scale-admin-backend --format='{{.Created}}' 2>/dev/null || echo "no container")

    echo ""
    echo "[deploy-prod] Local HEAD:    $LOCAL_SHA"
    echo "[deploy-prod] origin/main:   $ORIGIN_SHA"
    echo "[deploy-prod] Currently deployed container: $CURRENT_DEPLOYED"
    echo "[deploy-prod] Will deploy commit: $(git log --format='%h %s' -1 origin/main)"
    echo ""

    # 4. Confirm
    read -r -p "[deploy-prod] Proceed? Type 'yes': " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
      echo "[deploy-prod] Cancelled."
      exit 0
    fi

    # 5. Pull
    echo ""
    echo "[deploy-prod] === Step 1/4: Pull ==="
    git pull --ff-only origin main

    # 6. Build (inject git SHA + UTC timestamp for /api/version)
    echo ""
    echo "[deploy-prod] === Step 2/4: Build ==="
    BUILD_SHA=$(git rev-parse --short HEAD)
    export BUILD_SHA
    BUILT_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    export BUILT_AT
    echo "[deploy-prod] BUILD_SHA=$BUILD_SHA BUILT_AT=$BUILT_AT"
    # --pull: the images build FROM node:26-alpine and nginx:alpine, and without it the build
    # reuses whatever those tags pointed to when they were last fetched here, so a Node release
    # never reached the containers (26.13.0 came out 2026-10-28; they still ran 26.12.1 on 10-30).
    docker compose "${COMPOSE_FILES[@]}" "${ENV_FILE[@]}" -p "$PROJECT" build --pull

    # 7. Up (entrypoint handles migrate + seed per BUG-REG-038)
    echo ""
    echo "[deploy-prod] === Step 3/4: Recreate containers ==="
    docker compose "${COMPOSE_FILES[@]}" "${ENV_FILE[@]}" -p "$PROJECT" up -d --force-recreate

    # 8. Verify
    echo ""
    echo "[deploy-prod] === Step 4/4: Verify ==="
    echo "[deploy-prod] Waiting 10s for backend startup..."
    sleep 10

    HEALTH=$(curl -s -o /dev/null -w "%{http_code}" https://weighly.frelikh.dev/api/health 2>/dev/null || echo "000")
    echo "[deploy-prod] Health endpoint: HTTP $HEALTH"

    if [ "$HEALTH" = "200" ]; then
      echo "[deploy-prod] ✅ Deploy successful"
      echo ""
      echo "[deploy-prod] New container:"
      docker inspect scale-admin-backend --format='  Created: {{.Created}}{{"\n"}}  Status: {{.State.Status}}'
      echo ""
      echo "[deploy-prod] To rollback: git checkout <previous-sha> && ./scripts/deploy-prod.sh deploy"
    else
      echo "[deploy-prod] ⚠️  Health check failed (HTTP $HEALTH)"
      echo "[deploy-prod] Recent backend logs:"
      docker logs --tail 30 scale-admin-backend
      exit 2
    fi
    ;;

  *)
    echo "Usage: $0 [deploy|status|logs]"
    echo ""
    echo "  deploy  - Full deploy ritual (preflight + pull + build + up + verify)"
    echo "  status  - Show current production state vs main"
    echo "  logs    - Tail backend logs (optional service name)"
    exit 1
    ;;
esac
