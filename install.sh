#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# NetSpeed GenieACS Installer (Ubuntu/Debian VPS amd64 & Armbian STB arm64)
# ==============================================================================

if [[ "${EUID}" -ne 0 ]]; then
  echo "[ERROR] Jalankan script ini sebagai root: sudo bash install.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH="$(dpkg --print-architecture)"
. /etc/os-release
DISTRO_ID="${ID:-ubuntu}"
CODENAME="${VERSION_CODENAME:-jammy}"

echo "============================================================"
echo " NetSpeed GenieACS Installer"
echo " OS: ${DISTRO_ID} (${CODENAME}) | Arch: ${ARCH}"
echo "============================================================"

echo "[1/6] Update paket dasar..."
apt-get update -y
apt-get install -y curl gnupg ca-certificates lsb-release openssl

# ------------------------------------------------------------------------------
# 2. Instalasi Node.js 20 LTS
# ------------------------------------------------------------------------------
if ! command -v node >/dev/null 2>&1 || [[ "$(node -v | cut -d. -f1 | tr -d v)" -lt 18 ]]; then
  echo "[2/6] Menginstal Node.js 20 LTS..."
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
else
  echo "[2/6] Node.js sudah terpasang: $(node -v)"
fi

# ------------------------------------------------------------------------------
# 3. Instalasi MongoDB
# ------------------------------------------------------------------------------
if ! command -v mongod >/dev/null 2>&1; then
  echo "[3/6] Menginstal MongoDB..."
  if [[ "${ARCH}" == "amd64" || "${ARCH}" == "arm64" ]]; then
    # Coba pasang mongodb-org 7.0 (untuk Ubuntu/Debian modern)
    MONGO_REPO_CODENAME="${CODENAME}"
    if [[ "${DISTRO_ID}" == "debian" && "${CODENAME}" == "trixie" ]]; then
      MONGO_REPO_CODENAME="bookworm"
    elif [[ "${DISTRO_ID}" == "ubuntu" && "${CODENAME}" == "noble" ]]; then
      MONGO_REPO_CODENAME="jammy"
    fi

    curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | \
      gpg --dearmor -o /usr/share/keyrings/mongodb-server-7.0.gpg --yes

    if [[ "${DISTRO_ID}" == "debian" ]]; then
      echo "deb [ signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] http://repo.mongodb.org/apt/debian ${MONGO_REPO_CODENAME}/mongodb-org/7.0 main" \
        > /etc/apt/sources.list.d/mongodb-org-7.0.list
    else
      echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu ${MONGO_REPO_CODENAME}/mongodb-org/7.0 multiverse" \
        > /etc/apt/sources.list.d/mongodb-org-7.0.list
    fi

    apt-get update -y || true
    if ! apt-get install -y mongodb-org; then
      echo "[WARN] mongodb-org 7.0 gagal dipasang (sering terjadi di STB ARM tanpa AVX)."
      echo "[INFO] Mencoba paket fallback 'mongodb' dari repo bawaan..."
      apt-get install -y mongodb || {
        echo "[ERROR] MongoDB gagal diinstal otomatis. Lihat README.md bagian STB Armbian."
        exit 1
      }
    fi
  fi
else
  echo "[3/6] MongoDB sudah terpasang."
fi

# Pastikan layanan MongoDB aktif
if systemctl list-unit-files | grep -q '^mongod\.service'; then
  systemctl enable --now mongod
elif systemctl list-unit-files | grep -q '^mongodb\.service'; then
  systemctl enable --now mongodb
fi

# ------------------------------------------------------------------------------
# 4. Instalasi GenieACS via NPM
# ------------------------------------------------------------------------------
echo "[4/6] Menginstal GenieACS..."
npm install -g genieacs

# ------------------------------------------------------------------------------
# 5. Setup User, Direktori & File Environment
# ------------------------------------------------------------------------------
echo "[5/6] Menyiapkan user genieacs, direktori, dan genieacs.env..."
if ! id -u genieacs >/dev/null 2>&1; then
  useradd --system --no-create-home --user-group genieacs
fi

mkdir -p /opt/genieacs/ext /var/log/genieacs
chown -R genieacs:genieacs /opt/genieacs /var/log/genieacs

if [[ ! -f /opt/genieacs/genieacs.env ]]; then
  cp "${SCRIPT_DIR}/genieacs.env.example" /opt/genieacs/genieacs.env
  JWT_SECRET="$(openssl rand -hex 24)"
  sed -i "s|GANTI_DENGAN_SECRET_ACAK_MINIMAL_32_KARAKTER|${JWT_SECRET}|g" /opt/genieacs/genieacs.env
  chown genieacs:genieacs /opt/genieacs/genieacs.env
  chmod 600 /opt/genieacs/genieacs.env
  echo "[INFO] /opt/genieacs/genieacs.env dibuat dengan JWT secret acak."
else
  echo "[INFO] /opt/genieacs/genieacs.env sudah ada, tidak ditimpa."
fi

# ------------------------------------------------------------------------------
# 6. Pasang & Jalankan Systemd Services
# ------------------------------------------------------------------------------
echo "[6/6] Memasang unit systemd GenieACS..."
BIN_DIR="$(dirname "$(command -v genieacs-cwmp)")"

for svc in genieacs-cwmp genieacs-nbi genieacs-fs genieacs-ui; do
  cp "${SCRIPT_DIR}/systemd/${svc}.service" "/etc/systemd/system/${svc}.service"
  sed -i "s|/usr/bin/${svc}|${BIN_DIR}/${svc}|g" "/etc/systemd/system/${svc}.service"
done

systemctl daemon-reload
for svc in genieacs-cwmp genieacs-nbi genieacs-fs genieacs-ui; do
  systemctl enable --now "${svc}"
done

echo "============================================================"
echo " Instalasi GenieACS selesai!"
echo " Jalankan 'bash ${SCRIPT_DIR}/status.sh' untuk cek layanan."
echo "============================================================"
