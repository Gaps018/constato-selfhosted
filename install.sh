#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════════════════════════
#  Constato Self-Hosted — Instalador y reconfigurador guiado
#
#  Uso interactivo:
#    ./install.sh
#
#  Uso automatizado (sin preguntas):
#    ./install.sh --non-interactive --domain=miempresa.com --mode=subdomain \
#                 --port=8084 --registry=ghcr.io/gaps018 --tz=Europe/Madrid
#
#  Re-ejecutable sin riesgo:
#    Si ya existe .env, conserva DB_PASSWORD, JWT_SECRET, JWT_EMP_SECRET,
#    NFC_SALT, machine-id y todos tus datos; solo actualiza la configuración
#    de red/registro y regenera nginx.conf.
# ═══════════════════════════════════════════════════════════════════════════

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

ENV_FILE=".env"
DATA_DIR="./data"
NON_INTERACTIVE=0
FLAG_DOMAIN=""
FLAG_MODE=""
FLAG_PORT=""
FLAG_REGISTRY=""
FLAG_TZ=""

for arg in "$@"; do
  case "$arg" in
    --non-interactive) NON_INTERACTIVE=1 ;;
    --domain=*)        FLAG_DOMAIN="${arg#*=}" ;;
    --mode=*)          FLAG_MODE="${arg#*=}" ;;
    --port=*)          FLAG_PORT="${arg#*=}" ;;
    --registry=*)      FLAG_REGISTRY="${arg#*=}" ;;
    --tz=*)            FLAG_TZ="${arg#*=}" ;;
    --help|-h)
      sed -n '4,18p' "$0"
      exit 0
      ;;
    *) echo "❌ Argumento desconocido: $arg (usa --help)"; exit 1 ;;
  esac
done

get_env_val() {
  local key="$1" def="$2"
  if [ -f "$ENV_FILE" ]; then
    local val
    val=$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)
    if [ -n "$val" ]; then
      echo "$val"
      return
    fi
  fi
  echo "$def"
}

set_env_val() {
  local key="$1" val="$2"
  if grep -qE "^#? *${key}=" "$ENV_FILE"; then
    # Reemplazar primera coincidencia activa o comentada
    local escaped
    escaped=$(printf '%s' "$val" | sed -e 's/[&|\\]/\\&/g')
    sed -i "0,/^#\? *${key}=.*/s|^#\? *${key}=.*|${key}=${escaped}|" "$ENV_FILE"
  else
    echo "${key}=${val}" >> "$ENV_FILE"
  fi
}

echo ""
echo "══════════════════════════════════════════════════════════"
echo "  Constato Self-Hosted — Instalación y configuración"
echo "══════════════════════════════════════════════════════════"

if ! command -v docker >/dev/null 2>&1; then
  echo "❌ Docker no está instalado. Instálalo primero: https://get.docker.com"
  exit 1
fi

if ! command -v openssl >/dev/null 2>&1; then
  echo "❌ openssl no está instalado."
  exit 1
fi

# ── Leer valores actuales (si existen) o defaults ──────────────────────────
CUR_DOMAIN="$(get_env_val DOMAIN _)"
CUR_MODE="$(get_env_val ROUTING_MODE path)"
CUR_PORT="$(get_env_val HTTP_PORT 8080)"
CUR_REGISTRY="$(get_env_val CONSTATO_REGISTRY ghcr.io/gaps018)"
CUR_TZ="$(get_env_val TZ Europe/Madrid)"
DATA_DIR="$(get_env_val DATA_DIR ./data)"
DATA_DIR="${DATA_DIR:-./data}"

DOMAIN="${FLAG_DOMAIN:-$CUR_DOMAIN}"
ROUTING_MODE="${FLAG_MODE:-$CUR_MODE}"
HTTP_PORT="${FLAG_PORT:-$CUR_PORT}"
REGISTRY="${FLAG_REGISTRY:-$CUR_REGISTRY}"
TZ_VAL="${FLAG_TZ:-$CUR_TZ}"

# ── Asistente interactivo (4 preguntas, todas con Enter = defecto) ─────────
if [ "$NON_INTERACTIVE" -eq 0 ] && [ -t 0 ]; then
  echo ""
  echo "  Pulsa Enter para aceptar el valor entre corchetes."
  echo ""

  if [ -z "$FLAG_DOMAIN" ]; then
    echo "  1) Dominio (o '_' para acceso por IP directa sin dominio):"
    echo "     Ejemplos: miempresa.com  |  _"
    read -r -p "     Dominio [${CUR_DOMAIN}]: " IN_DOMAIN
    DOMAIN="${IN_DOMAIN:-$CUR_DOMAIN}"
  fi
  DOMAIN="$(printf '%s' "$DOMAIN" | tr -d '[:space:]' | sed 's|^https\?://||; s|/.*$||')"
  [ -z "$DOMAIN" ] && DOMAIN="_"

  if [ "$DOMAIN" = "_" ]; then
    ROUTING_MODE="path"
    echo "     ℹ Acceso por IP directa → modo 'path' (rutas)."
  elif [ -z "$FLAG_MODE" ]; then
    echo ""
    echo "  2) ¿Qué arquitectura de red deseas utilizar?"
    echo "     1) Rutas       (ej. https://${DOMAIN}/empleado/) — Más fácil"
    echo "     2) Subdominios (ej. https://empleado.${DOMAIN}/) — Zero-Trust en terminal"
    DEF_M=1
    [ "$CUR_MODE" = "subdomain" ] && DEF_M=2
    read -r -p "     Elige 1 o 2 [${DEF_M}]: " IN_MODE
    IN_MODE="${IN_MODE:-$DEF_M}"
    if [ "$IN_MODE" = "2" ]; then
      ROUTING_MODE="subdomain"
    else
      ROUTING_MODE="path"
    fi
  fi

  if [ -z "$FLAG_PORT" ]; then
    echo ""
    read -r -p "  3) Puerto HTTP local expuesto por Nginx [${CUR_PORT}]: " IN_PORT
    HTTP_PORT="${IN_PORT:-$CUR_PORT}"
  fi

  if [ -z "$FLAG_REGISTRY" ]; then
    echo ""
    echo "  4) Registro de imágenes Docker:"
    echo "     1) GitHub Container Registry (ghcr.io/gaps018) [Recomendado]"
    echo "     2) Docker Hub espejo         (docker.io/gaps018)"
    DEF_R=1
    [ "$CUR_REGISTRY" = "docker.io/gaps018" ] && DEF_R=2
    read -r -p "     Elige 1 o 2 [${DEF_R}]: " IN_REG
    IN_REG="${IN_REG:-$DEF_R}"
    if [ "$IN_REG" = "2" ]; then
      REGISTRY="docker.io/gaps018"
    else
      REGISTRY="ghcr.io/gaps018"
    fi
  fi
fi

# ── Validaciones ───────────────────────────────────────────────────────────
DOMAIN="$(printf '%s' "$DOMAIN" | tr -d '[:space:]' | sed 's|^https\?://||; s|/.*$||')"
[ -z "$DOMAIN" ] && DOMAIN="_"
if [ "$DOMAIN" != "_" ] && ! [[ "$DOMAIN" =~ ^[a-zA-Z0-9.-]+$ ]]; then
  echo "❌ Dominio inválido: '$DOMAIN' (usa solo letras, números, puntos y guiones, o '_')."
  exit 1
fi
if [ "$DOMAIN" = "_" ]; then
  ROUTING_MODE="path"
fi
if [ "$ROUTING_MODE" != "path" ] && [ "$ROUTING_MODE" != "subdomain" ]; then
  echo "❌ Modo de red inválido: '$ROUTING_MODE' (usa 'path' o 'subdomain')."
  exit 1
fi
if ! [[ "$HTTP_PORT" =~ ^[0-9]+$ ]] || [ "$HTTP_PORT" -lt 1 ] || [ "$HTTP_PORT" -gt 65535 ]; then
  echo "❌ Puerto inválido: '$HTTP_PORT' (1–65535)."
  exit 1
fi
REGISTRY="${REGISTRY%/}"

# ── Carpetas persistentes y Machine ID ─────────────────────────────────────
mkdir -p "$DATA_DIR/postgres" "$DATA_DIR/redis" "$DATA_DIR/config" \
         "$DATA_DIR/uploads" "$DATA_DIR/logs" "$DATA_DIR/backups"

if [ ! -f "$DATA_DIR/config/machine-id" ]; then
  if [ -f /etc/machine-id ] && [ -s /etc/machine-id ]; then
    cp /etc/machine-id "$DATA_DIR/config/machine-id"
  else
    openssl rand -hex 16 > "$DATA_DIR/config/machine-id"
  fi
  echo "✓ Machine ID persistente creado en $DATA_DIR/config/machine-id"
fi
MACHINE_ID="$(tr -d '[:space:]' < "$DATA_DIR/config/machine-id")"

# ── Crear o actualizar .env conservando secretos existentes ────────────────
if [ ! -f "$ENV_FILE" ]; then
  cp .env.example "$ENV_FILE"
  DB_PASS=$(openssl rand -hex 24)
  JWT_SEC=$(openssl rand -hex 32)
  JWT_EMP=$(openssl rand -hex 32)
  NFC_S=$(openssl rand -hex 16)
  set_env_val "DB_PASSWORD" "$DB_PASS"
  set_env_val "JWT_SECRET" "$JWT_SEC"
  set_env_val "JWT_EMP_SECRET" "$JWT_EMP"
  set_env_val "NFC_SALT" "$NFC_S"
  chmod 600 "$ENV_FILE"
  echo "✓ Archivo .env generado con secretos aleatorios únicos"
else
  echo "ℹ .env ya existe — se conservan DB_PASSWORD, JWT_SECRET, JWT_EMP_SECRET y NFC_SALT"
fi

set_env_val "DOMAIN" "$DOMAIN"
set_env_val "ROUTING_MODE" "$ROUTING_MODE"
set_env_val "HTTP_PORT" "$HTTP_PORT"
set_env_val "CONSTATO_REGISTRY" "$REGISTRY"
set_env_val "TZ" "$TZ_VAL"

# Configurar CORS_ORIGINS coherente sin pisar dominios extra añadidos por el usuario
if [ "$DOMAIN" != "_" ]; then
  CUR_CORS="$(get_env_val CORS_ORIGINS "")"
  if [ "$ROUTING_MODE" = "subdomain" ]; then
    REQ_ORIGINS="https://admin.${DOMAIN},https://empleado.${DOMAIN},https://terminal.${DOMAIN}"
  else
    REQ_ORIGINS="https://${DOMAIN}"
  fi
  if [ -z "$CUR_CORS" ]; then
    set_env_val "CORS_ORIGINS" "$REQ_ORIGINS"
  else
    MERGED="$CUR_CORS"
    IFS=',' read -ra ARR <<< "$REQ_ORIGINS"
    for orig in "${ARR[@]}"; do
      if [[ ",${MERGED}," != *",${orig},"* ]]; then
        MERGED="${MERGED},${orig}"
      fi
    done
    set_env_val "CORS_ORIGINS" "$MERGED"
  fi
fi

# ── Generar nginx.conf desde plantilla endurecida ──────────────────────────
NGINX_CHANGED=0
OLD_HASH=""
[ -f nginx.conf ] && OLD_HASH="$(sha256sum nginx.conf | awk '{print $1}')"

if [ "$ROUTING_MODE" = "subdomain" ] && [ "$DOMAIN" != "_" ]; then
  if [ ! -f templates/subdomain.conf.template ]; then
    echo "❌ Falta templates/subdomain.conf.template"
    exit 1
  fi
  sed "s|__DOMAIN__|${DOMAIN}|g" templates/subdomain.conf.template > nginx.conf
  echo "✓ nginx.conf generado en modo SUBDOMINIOS Zero-Trust para *.${DOMAIN}"
else
  if [ -f templates/path.conf.template ]; then
    cp templates/path.conf.template nginx.conf
  fi
  echo "✓ nginx.conf generado en modo RUTAS (IP directa / ${DOMAIN})"
fi

NEW_HASH="$(sha256sum nginx.conf | awk '{print $1}')"
[ "$OLD_HASH" != "$NEW_HASH" ] && NGINX_CHANGED=1

# ── Descargar y arrancar contenedores ──────────────────────────────────────
echo ""
echo "↓ Descargando imágenes desde ${REGISTRY}..."
docker compose pull

echo "↑ Arrancando servicios..."
docker compose up -d
if [ "$NGINX_CHANGED" -eq 1 ]; then
  docker compose up -d --force-recreate nginx
fi

echo ""
echo "══════════════════════════════════════════════════════════"
echo "  ✓ Constato está listo (${ROUTING_MODE} · puerto ${HTTP_PORT})"
echo "══════════════════════════════════════════════════════════"
if [ "$ROUTING_MODE" = "subdomain" ] && [ "$DOMAIN" != "_" ]; then
  echo "  · Panel Admin:     https://admin.${DOMAIN}/"
  echo "  · Portal Empleado: https://empleado.${DOMAIN}/"
  echo "  · Terminal Kiosko: https://terminal.${DOMAIN}/  (Zero-Trust)"
  echo ""
  echo "  Configura estos 3 Proxy Hosts en Nginx Proxy Manager / Caddy / Traefik"
  echo "  apuntando los 3 a la IP de este servidor y puerto ${HTTP_PORT}:"
  echo "    - admin.${DOMAIN}    → http://<IP_SERVIDOR>:${HTTP_PORT}"
  echo "    - empleado.${DOMAIN} → http://<IP_SERVIDOR>:${HTTP_PORT}"
  echo "    - terminal.${DOMAIN} → http://<IP_SERVIDOR>:${HTTP_PORT}"
  echo "  (Desactiva 'Cache Assets' sobre /sw.js e index.html)"
else
  HOST_SHOW="$DOMAIN"
  [ "$HOST_SHOW" = "_" ] && HOST_SHOW="<IP_SERVIDOR>"
  echo "  · Panel Admin:     http://${HOST_SHOW}:${HTTP_PORT}/"
  echo "  · Portal Empleado: http://${HOST_SHOW}:${HTTP_PORT}/empleado/"
  echo "  · Terminal Kiosko: http://${HOST_SHOW}:${HTTP_PORT}/terminal/"
  echo "  · Canal Denuncias: http://${HOST_SHOW}:${HTTP_PORT}/denuncia"
fi
echo "  · Salud API:       http://127.0.0.1:${HTTP_PORT}/api/health"
echo "  · Machine ID:      ${MACHINE_ID}"
echo ""
echo "  Puedes volver a ejecutar ./install.sh cuando quieras para cambiar"
echo "  entre IP directa, Rutas y Subdominios sin perder datos ni secretos."
echo ""
