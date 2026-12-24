#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════════════════════════
#  Constato Self-Hosted — Instalador rápido (2 minutos)
# ═══════════════════════════════════════════════════════════════════════════

DATA_DIR="./data"

echo ""
echo "══════════════════════════════════════════════════════"
echo "  Constato Self-Hosted — Instalación rápida"
echo "══════════════════════════════════════════════════════"

if ! command -v docker >/dev/null 2>&1; then
  echo "❌ Docker no está instalado. Instálalo primero: https://get.docker.com"
  exit 1
fi

if ! command -v openssl >/dev/null 2>&1; then
  echo "❌ openssl no está instalado."
  exit 1
fi

mkdir -p "$DATA_DIR/postgres" "$DATA_DIR/redis" "$DATA_DIR/config" \
         "$DATA_DIR/uploads" "$DATA_DIR/logs" "$DATA_DIR/backups"

# Machine ID persistente (vincula tu licencia si amplías a un plan de pago)
if [ ! -f "$DATA_DIR/config/machine-id" ]; then
  if [ -f /etc/machine-id ]; then
    cp /etc/machine-id "$DATA_DIR/config/machine-id"
  else
    openssl rand -hex 16 > "$DATA_DIR/config/machine-id"
  fi
  echo "✓ Machine ID persistente creado en $DATA_DIR/config/machine-id"
fi

if [ ! -f .env ]; then
  cp .env.example .env
  DB_PASS=$(openssl rand -hex 24)
  JWT_SEC=$(openssl rand -hex 32)
  JWT_EMP=$(openssl rand -hex 32)
  NFC_S=$(openssl rand -hex 16)

  sed -i "s|DB_PASSWORD=.*|DB_PASSWORD=${DB_PASS}|" .env
  sed -i "s|JWT_SECRET=.*|JWT_SECRET=${JWT_SEC}|" .env
  sed -i "s|JWT_EMP_SECRET=.*|JWT_EMP_SECRET=${JWT_EMP}|" .env
  sed -i "s|NFC_SALT=.*|NFC_SALT=${NFC_S}|" .env
  echo "✓ Archivo .env generado con secretos aleatorios únicos"
else
  echo "ℹ .env ya existe — se conservan tus secretos actuales"
fi

HTTP_PORT=$(grep -E '^HTTP_PORT=' .env | cut -d= -f2 || echo "8080")
HTTP_PORT="${HTTP_PORT:-8080}"

echo "↓ Descargando imágenes..."
docker compose pull

echo "↑ Arrancando servicios..."
docker compose up -d

echo ""
echo "✓ Constato está arrancando."
echo "  · Panel Admin:     http://localhost:${HTTP_PORT}/"
echo "  · Portal Empleado: http://localhost:${HTTP_PORT}/empleado/"
echo "  · Terminal Kiosko: http://localhost:${HTTP_PORT}/terminal/"
echo "  · Estado API:      http://localhost:${HTTP_PORT}/api/health"
echo ""
echo "  En el asistente inicial podrás elegir:"
echo "    1) Plan Gratis para siempre (hasta 5 empleados)"
echo "    2) Prueba Enterprise 30 días"
echo "    3) Activar licencia comercial Ed25519"
echo ""
