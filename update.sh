#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════════════════════════
#  Constato Self-Hosted — Actualización segura con backup SQL previo
# ═══════════════════════════════════════════════════════════════════════════

DATA_DIR=$(grep -E '^DATA_DIR=' .env 2>/dev/null | cut -d= -f2 || echo "./data")
DATA_DIR="${DATA_DIR:-./data}"
HTTP_PORT=$(grep -E '^HTTP_PORT=' .env 2>/dev/null | cut -d= -f2 || echo "8080")
HTTP_PORT="${HTTP_PORT:-8080}"
STAMP=$(date +%Y%m%d_%H%M%S)

mkdir -p "$DATA_DIR/backups"

if docker ps --format '{{.Names}}' | grep -q '^constato-db$'; then
  echo "→ Creando copia de seguridad SQL antes de actualizar..."
  docker exec constato-db pg_dump -U asistencia asistencia | gzip > "$DATA_DIR/backups/pre_update_${STAMP}.sql.gz"
  echo "✓ Backup guardado en $DATA_DIR/backups/pre_update_${STAMP}.sql.gz"
fi

echo "↓ Descargando últimas imágenes..."
docker compose pull

echo "↑ Reiniciando contenedores..."
docker compose up -d

echo "→ Verificando salud de la API..."
for i in $(seq 1 20); do
  if curl -fsS "http://127.0.0.1:${HTTP_PORT}/api/health" >/dev/null 2>&1; then
    echo "✓ Constato actualizado y operativo."
    exit 0
  fi
  sleep 2
done

echo "⚠ La API tardó más de lo esperado en responder. Revisa: docker compose logs -f backend"
exit 1
