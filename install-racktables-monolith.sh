#!/usr/bin/env bash
#
# install-racktables-monolith.sh
#
# Instalasi otomatis RackTables (DCIM — Data Center Infrastructure
# Management) arsitektur MONOLITH (1 server) untuk Ubuntu 24.04 LTS
# (Noble Numbat).
#
# RackTables adalah alternatif ringan untuk NetBox — fokus pada
# dokumentasi rack fisik, device, IP, dan koneksi kabel, dengan UI
# klasik PHP (tanpa framework berat).
#
# CATATAN PENTING: RackTables TIDAK punya file init.sql / cara instalasi
# database via CLI — instalasi database WAJIB diselesaikan lewat WEB
# INSTALLER WIZARD (install.php) yang otomatis membuat schema & file
# konfigurasi 'secret.php'. Script ini menyiapkan SEMUA prasyarat
# (Apache, PHP, MariaDB, source code, permission) sampai siap untuk
# wizard tersebut — langkah terakhir tetap harus diselesaikan manual
# lewat browser (lihat instruksi di akhir script & README.md).
#
# Komponen yang diinstall:
#   - Apache2 + PHP (RackTables 0.22.x mendukung PHP 7.4 - 8.3)
#   - MariaDB
#   - RackTables 0.22.0 (dari source resmi GitHub)
#
# Penggunaan:
#   sudo bash install-racktables-monolith.sh
#
set -euo pipefail

log() { echo -e "\n\033[1;32m[+] $1\033[0m"; }
err() { echo -e "\n\033[1;31m[!] $1\033[0m" >&2; }

RACKTABLES_VERSION="0.22.0"
TIMEZONE="Asia/Jakarta"
DB_NAME="racktables_db"
DB_USER="racktables"
DB_PASSWORD="$(openssl rand -base64 18 | tr -d '=+/' | cut -c1-20)"
MYSQL_ROOT_PASSWORD="$(openssl rand -base64 18 | tr -d '=+/' | cut -c1-20)"
CRED_FILE="/root/racktables-credentials.txt"
INSTALL_DIR="/var/www/html/racktables"

if [[ $EUID -ne 0 ]]; then
   err "Script ini harus dijalankan sebagai root (gunakan: sudo bash $0)"
   exit 1
fi

if ! grep -q "24.04" /etc/os-release 2>/dev/null; then
    err "PERINGATAN: Script ini didesain untuk Ubuntu 24.04. OS Anda mungkin berbeda."
    read -rp "Lanjutkan tetap? (y/N): " confirm
    [[ "$confirm" =~ ^[Yy]$ ]] || exit 1
fi

# ─────────────────────────────────────────────
# 1. Update sistem & set timezone
# ─────────────────────────────────────────────
log "Step 1/7: Update sistem & set timezone"
apt-get update -qq
apt-get upgrade -y -qq
timedatectl set-timezone "${TIMEZONE}"

# ─────────────────────────────────────────────
# 2. Install Apache2 + PHP + ekstensi yang dibutuhkan RackTables
# ─────────────────────────────────────────────
log "Step 2/7: Install Apache2 + PHP + ekstensi"
apt-get install -y -qq \
    apache2 \
    php php-mysql php-gd php-ldap php-snmp php-xml php-mbstring php-curl \
    libapache2-mod-php \
    wget curl

# ─────────────────────────────────────────────
# 3. Install MariaDB
# ─────────────────────────────────────────────
log "Step 3/7: Install MariaDB Server & siapkan database kosong"
apt-get install -y -qq mariadb-server mariadb-client

systemctl enable --now mariadb

mysql --user=root <<-EOSQL
    ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
    FLUSH PRIVILEGES;
EOSQL

mysql --user=root --password="${MYSQL_ROOT_PASSWORD}" <<-EOSQL
    CREATE DATABASE ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
    CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASSWORD}';
    GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
    FLUSH PRIVILEGES;
EOSQL

# ─────────────────────────────────────────────
# 4. Download source RackTables resmi
# ─────────────────────────────────────────────
log "Step 4/7: Download source RackTables ${RACKTABLES_VERSION}"
cd /tmp
wget -q "https://github.com/RackTables/racktables/archive/refs/tags/RackTables-${RACKTABLES_VERSION}.tar.gz" \
    -O racktables.tar.gz
tar -xzf racktables.tar.gz

mkdir -p "${INSTALL_DIR}"
cp -r "racktables-RackTables-${RACKTABLES_VERSION}"/* "${INSTALL_DIR}/"

# ─────────────────────────────────────────────
# 5. Siapkan secret.php kosong yang writable (dibutuhkan web installer)
# ─────────────────────────────────────────────
log "Step 5/7: Menyiapkan file secret.php kosong (akan diisi otomatis oleh web installer)"
touch "${INSTALL_DIR}/wwwroot/inc/secret.php"
chmod 666 "${INSTALL_DIR}/wwwroot/inc/secret.php"

# ─────────────────────────────────────────────
# 6. Konfigurasi Apache Virtual Host
# ─────────────────────────────────────────────
log "Step 6/7: Konfigurasi Apache Virtual Host"

cat > /etc/apache2/sites-available/racktables.conf <<-EOF
<VirtualHost *:80>
    ServerName racktables.local
    DocumentRoot ${INSTALL_DIR}/wwwroot

    <Directory ${INSTALL_DIR}/wwwroot>
        Options FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    ErrorLog \${APACHE_LOG_DIR}/racktables-error.log
    CustomLog \${APACHE_LOG_DIR}/racktables-access.log combined
</VirtualHost>
EOF

a2ensite racktables.conf >/dev/null 2>&1 || true
a2dissite 000-default >/dev/null 2>&1 || true
a2enmod rewrite >/dev/null 2>&1 || true

# Permission
chown -R www-data:www-data "${INSTALL_DIR}"
find "${INSTALL_DIR}/wwwroot" -type d -exec chmod 755 {} \;
find "${INSTALL_DIR}/wwwroot" -type f -exec chmod 644 {} \;
chmod 666 "${INSTALL_DIR}/wwwroot/inc/secret.php"

# ─────────────────────────────────────────────
# 7. Enable & restart service
# ─────────────────────────────────────────────
log "Step 7/7: Enable & restart Apache, MariaDB"
systemctl restart apache2
systemctl enable apache2 mariadb

if command -v ufw &>/dev/null && ufw status | grep -q "Status: active"; then
    log "UFW terdeteksi aktif — membuka port 80 (web)"
    ufw allow 80/tcp comment "RackTables Web UI"
fi

rm -rf /tmp/racktables.tar.gz "/tmp/racktables-RackTables-${RACKTABLES_VERSION}"

cat > "${CRED_FILE}" <<-EOF
=== Kredensial Instalasi RackTables (SIMPAN LALU HAPUS FILE INI!) ===
Tanggal instalasi : $(date)

Kredensial MySQL/MariaDB (masukkan ini ke Web Installer Wizard):
  MySQL root password  : ${MYSQL_ROOT_PASSWORD}
  Database name         : ${DB_NAME}
  Database username      : ${DB_USER}
  Database password      : ${DB_PASSWORD}

Login RackTables (username 'admin', password diatur SAAT proses
wizard di step terakhir, atau via menu setelah login pertama).
EOF
chmod 600 "${CRED_FILE}"

IP_ADDR=$(hostname -I | awk '{print $1}')

echo ""
echo "════════════════════════════════════════════════════════"
echo "  PRASYARAT SELESAI — LANJUTKAN VIA WEB INSTALLER WIZARD"
echo "════════════════════════════════════════════════════════"
echo ""
echo "  Semua komponen (Apache, PHP, MariaDB, source RackTables)"
echo "  sudah siap. LANGKAH TERAKHIR wajib diselesaikan lewat browser:"
echo ""
echo "  1. Buka http://${IP_ADDR}/ — wizard instalasi akan muncul otomatis"
echo ""
echo "  2. Ikuti step wizard, saat diminta info database, isi:"
echo "       Connection type : TCP (bukan Unix socket)"
echo "       Host            : localhost"
echo "       Database        : ${DB_NAME}"
echo "       Username        : ${DB_USER}"
echo "       Password        : ${DB_PASSWORD}"
echo "     (lihat juga di ${CRED_FILE})"
echo ""
echo "  3. Wizard akan otomatis membuat schema database & file"
echo "     secret.php — tunggu sampai step 'congrats' muncul"
echo ""
echo "  4. SETELAH wizard selesai (PENTING, demi keamanan):"
echo "       sudo chmod 440 ${INSTALL_DIR}/wwwroot/inc/secret.php"
echo "       sudo chown www-data:www-data ${INSTALL_DIR}/wwwroot/inc/secret.php"
echo ""
echo "  5. Login pertama: username 'admin', password kosong — SEGERA"
echo "     atur password baru di menu Configuration > User management"
echo ""
echo "  6. Hapus/amankan file kredensial: rm ${CRED_FILE}"
echo ""
echo "════════════════════════════════════════════════════════"
