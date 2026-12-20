#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration – edit these
# ---------------------------------------------------------------------------
IMAGE="postgres:18.7"
NETWORK="dev-network"
CPUS=2
MEMORY="2G"
VOLUME_NAME="donut-pgdata"
CONTAINER_NAME="donut-postgres"

# Postgres credentials (change these!)
POSTGRES_USER="${POSTGRES_USER:-donut}"
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-donut-dev-password}"
POSTGRES_DB="${POSTGRES_DB:-donut}"

# Optional host port binding (bound to 127.0.0.1 only)
HOST_PORT=5432
CONTAINER_PORT=5432

# Set to 1 (or pass --dry-run) to print the final command without executing
DRY_RUN=0

# ---------------------------------------------------------------------------
# Preconditions
# ---------------------------------------------------------------------------
# Ensure the Apple container system is running
if ! container system status &>/dev/null; then
  echo "Starting container system…"
  container system start
fi

# Ensure the shared network exists
if ! container network ls --quiet 2>/dev/null | grep -q "^${NETWORK}$"; then
  echo "Creating network ${NETWORK}…"
  container network create "${NETWORK}"
fi

# Ensure the named volume exists (better I/O than bind mounts)
if ! container volume list --quiet 2>/dev/null | grep -q "^${VOLUME_NAME}$"; then
  echo "Creating volume ${VOLUME_NAME}…"
  container volume create "${VOLUME_NAME}"
fi

# ---------------------------------------------------------------------------
# Argument parsing (simple)
# ---------------------------------------------------------------------------
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *)
      echo "Unknown argument: $arg" >&2
      echo "Usage: $0 [--dry-run]" >&2
      exit 1
      ;;
  esac
done

# ---------------------------------------------------------------------------
# Stop/remove existing container if present (data lives in the volume)
# ---------------------------------------------------------------------------
if container list --all --quiet 2>/dev/null | grep -q "^${CONTAINER_NAME}$"; then
  echo "Stopping and removing existing container ${CONTAINER_NAME}…"
  container stop "${CONTAINER_NAME}" >/dev/null 2>&1 || true
  container delete "${CONTAINER_NAME}" >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------------------
# Launch
# ---------------------------------------------------------------------------
# Mount the volume at /var/lib/postgresql (not .../data) to avoid
# lost+found / permission issues with named volumes on Apple containers.
# Postgres will create its data directory underneath.
#
# The container joins the same network as the app container so it can be
# reached by name (e.g. donut-postgres:5432).
#
# Port is optionally published to 127.0.0.1 only.

CMD=(
  container run
  --name "${CONTAINER_NAME}"
  --detach
  --cpus "${CPUS}"
  --memory "${MEMORY}"
  --network "${NETWORK}"
  --volume "${VOLUME_NAME}:/var/lib/postgresql"
  --env "POSTGRES_USER=${POSTGRES_USER}"
  --env "POSTGRES_PASSWORD=${POSTGRES_PASSWORD}"
  --env "POSTGRES_DB=${POSTGRES_DB}"
  -p "127.0.0.1:${HOST_PORT}:${CONTAINER_PORT}"
  "${IMAGE}"
)

if [[ "${DRY_RUN}" -eq 1 ]]; then
  echo "Dry-run – would execute:"
  printf ' %q' "${CMD[@]}"
  echo
  exit 0
fi

echo "Starting Postgres container ${CONTAINER_NAME} on network ${NETWORK}…"
exec "${CMD[@]}"
echo
echo "Postgres is running."
echo "  From other containers on ${NETWORK}: ${CONTAINER_NAME}:5432"
echo "  From the host: 127.0.0.1:${HOST_PORT}"
echo "  User: ${POSTGRES_USER}  DB: ${POSTGRES_DB}"
echo "  Password: (set via POSTGRES_PASSWORD or default)"
echo
echo "To follow logs: container logs -f ${CONTAINER_NAME}"
echo "To stop:        container stop ${CONTAINER_NAME}"
