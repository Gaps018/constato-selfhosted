# Constato Self-Hosted

Control horario legal (RD-ley 8/2019 · Codul Muncii ITM), cuadrantes, vacaciones, cierre de mes, pre-nóminas y cumplimiento laboral en tu propio servidor.

- **Web oficial:** https://www.constato.es/
- **Código fuente:** propietario (este repositorio contiene únicamente los archivos de despliegue Docker para instalar y actualizar imágenes oficiales compiladas).

---

## Instalación rápida (2 minutos)

Requisitos: Docker Engine 24+, Docker Compose v2+, `openssl` y 2 GB de RAM.

```bash
git clone https://github.com/Gaps018/constato-selfhosted.git
cd constato-selfhosted
chmod +x install.sh update.sh
./install.sh
```

El asistente te hace solo **4 preguntas** (puedes pulsar *Enter* para aceptar los valores por defecto):
1. **Dominio o `_` (IP directa sin dominio).**
2. **Arquitectura de red:**
   - **Rutas** (`https://tuempresa.com/`, `/empleado/`, `/terminal/`) — más sencillo.
   - **Subdominios Zero-Trust** (`admin.tuempresa.com`, `empleado.tuempresa.com`, `terminal.tuempresa.com`) — aísla el kiosko con allowlist estricta y rate-limit L7 en Nginx.
3. **Puerto HTTP local** (`8080` por defecto).
4. **Registro Docker** (`ghcr.io/gaps018` recomendado o espejo `docker.io/gaps018`).

¿Empezaste por IP y ahora tienes dominio? **Vuelve a ejecutar `./install.sh`**: conserva tu base de datos, secretos y `Machine ID`, actualiza `.env` y regenera `nginx.conf` automáticamente.

Modo sin preguntas (automatización / CI):

```bash
./install.sh --non-interactive --domain=miempresa.com --mode=subdomain --port=8080 --registry=ghcr.io/gaps018
```

Al terminar, abre en tu navegador:
- **Modo Rutas:** `http://TU_IP:8080/` · `/empleado/` · `/terminal/`
- **Modo Subdominios:** `https://admin.TU_DOMINIO/` · `https://empleado.TU_DOMINIO/` · `https://terminal.TU_DOMINIO/` *(apunta los 3 subdominios al mismo puerto en Nginx Proxy Manager / Caddy / Traefik)*

En el asistente inicial podrás elegir:
1. **Plan Gratis para siempre (`FREE`)** — hasta **5 empleados activos**, sin tarjeta ni caducidad.
2. **Prueba completa 30 días (`ENTERPRISE`)** — para evaluar todos los módulos antes de decidir.
3. **Ya tengo una licencia** — pega tu clave comercial Ed25519 ligada a tu `Machine ID`.

> **Producción:** coloca un reverse proxy HTTPS (Nginx Proxy Manager, Caddy o Traefik) delante del puerto elegido (y desactiva *Cache Assets* sobre `/sw.js` e `index.html`).

---

## Planes disponibles

| Plan | Empleados | Incluye |
|---|---|---|
| **FREE (Gratis perpetuo)** | Hasta **5 activos** | Fichajes (Web/PIN/QR/NFC), Empleados, Horarios, Cuadrante manual, Solicitudes/Vacaciones, Control de jornada, Incidencias, Horas extra (80h), Cierre de mes, Estadillo, Informes + PDF Inspección RD-ley 8/2019 / ITM, 1 sede |
| **ESSENTIAL** | Desde 6 (por tramos) | Todo `FREE` ampliando límite de empleados + soporte técnico |
| **COMPLIANCE** | Según licencia | Todo `ESSENTIAL` + Canal de Denuncias (Ley 2/2023), Gestor Documental con firma, Teletrabajo y RGPD/LOPD |
| **PRO** *(incluye **PRO Micro ≤15 emp.**)* | Desde 10–15 hasta N | Todo `COMPLIANCE` + Pre-nóminas + Motor completo de Convenios, Pack Gestoría (A3/Sage/Nominasol/SAGA), Auto-Cuadrante SSE, Analítica interactiva y Costes, Comunicaciones, EPIs |
| **ENTERPRISE** | Ilimitado / Multi-sede | Todo `PRO` + Multi-sede ilimitada, Plan de Igualdad, Protocolo de Acoso, Equidad Retributiva, IA (Asistente, Scheduler, AI Act), API v1 y Webhooks |

¿Quieres ampliar de `FREE` a un plan superior? No tienes que reinstalar nada: copia tu `Machine ID` desde el botón de plan en el menú lateral y contáctanos en https://www.constato.es/.

---

## Actualizar a la última versión

```bash
./update.sh
```

El script crea automáticamente un backup SQL en `./data/backups/`, descarga las últimas imágenes y aplica las migraciones de base de datos al arrancar.

---

## Cambiar de registro Docker (GitHub GHCR ↔ Docker Hub)

Por defecto `.env` usa GitHub Container Registry (`CONSTATO_REGISTRY=ghcr.io/gaps018`).
Si prefieres descargar desde un espejo en Docker Hub, cambia una línea en tu `.env`:

```env
CONSTATO_REGISTRY=docker.io/gaps018
```

Y ejecuta `docker compose pull && docker compose up -d`.
