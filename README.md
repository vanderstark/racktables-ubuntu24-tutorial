# Tutorial Install RackTables (Monolith) di Ubuntu 24.04 LTS

Tutorial & script instalasi otomatis **RackTables** — aplikasi DCIM
(Data Center Infrastructure Management) klasik & ringan untuk
dokumentasi rack fisik, device, alokasi IP, dan koneksi kabel — untuk
Ubuntu 24.04 LTS (Noble Numbat).

> RackTables melengkapi
> [netbox-docker-compose](https://github.com/vanderstark/netbox-docker-compose)
> yang sudah ada — keduanya sama-sama DCIM, RackTables jauh lebih ringan
> resource-nya (PHP klasik tanpa framework berat) tapi UI lebih
> sederhana/klasik dibanding NetBox.

## Kenapa RackTables (vs NetBox yang Sudah Ada)

| | RackTables | NetBox |
|---|---|---|
| Resource usage | Sangat ringan (PHP + MySQL) | Lebih berat (Django + Redis + Postgres) |
| UI/UX | Klasik, fungsional, cepat | Modern, lebih kaya fitur |
| Fokus | Rack elevation, kabel, IP dasar | IPAM lengkap + DCIM + otomasi API kuat |
| API | Terbatas | REST API + GraphQL lengkap |
| Cocok untuk | Dokumentasi cepat, server lama, resource terbatas | Skala besar, integrasi otomasi (Ansible, dll) |

## ⚠️ Catatan Penting: Instalasi Wajib Lewat Web Installer

Berbeda dari kebanyakan aplikasi yang bisa di-setup 100% via script,
**RackTables tidak menyediakan cara CLI untuk inisialisasi database** —
proses ini WAJIB diselesaikan lewat **web installer wizard**
(`install.php`) yang muncul otomatis saat pertama kali membuka
RackTables di browser. Script `install-racktables-monolith.sh` di repo
ini menyiapkan **semua prasyarat** (Apache, PHP, MariaDB, source code,
permission file) sampai siap untuk wizard tersebut — langkah terakhir
(isi form database di browser) tetap manual, tapi cepat (< 2 menit).

## Struktur Repo

```
racktables-ubuntu24-tutorial/
├── install-racktables-monolith.sh    # Script utama: siapkan semua prasyarat
└── README.md                          # Dokumentasi ini
```

## Prasyarat

- Ubuntu Server 24.04 LTS (fresh install direkomendasikan)
- Akses `sudo`/root
- Minimal spek: 1 vCPU, 1GB RAM, 5GB disk (RackTables sangat ringan)
- Koneksi internet (untuk download source)

## Cara Pakai

### 1. Jalankan Script Persiapan

```bash
git clone https://github.com/<username>/racktables-ubuntu24-tutorial.git
cd racktables-ubuntu24-tutorial
chmod +x install-racktables-monolith.sh
sudo bash install-racktables-monolith.sh
```

Script akan otomatis:
1. Install Apache2 + PHP + ekstensi yang dibutuhkan (mysql, gd, ldap,
   snmp, xml, mbstring, curl)
2. Install MariaDB, buat database & user kosong untuk RackTables
3. Download source RackTables 0.22.0 resmi dari GitHub
4. Siapkan file `secret.php` kosong yang writable (dibutuhkan wizard)
5. Konfigurasi Apache Virtual Host
6. Simpan kredensial database di `/root/racktables-credentials.txt`

### 2. Selesaikan Instalasi via Web Installer

Setelah script selesai, script akan menampilkan kredensial database
yang perlu dimasukkan ke wizard:

1. Buka `http://<IP-SERVER>/` — wizard instalasi RackTables muncul otomatis
2. Ikuti step wizard:
   - Step "platform check" — pastikan semua centang hijau (PHP
     extension, dll — sudah disiapkan script)
   - Step "database connection" — isi:
     - Connection type: **TCP**
     - Host: `localhost`
     - Database: `racktables_db` (atau sesuai yang ditampilkan script)
     - Username & Password: sesuai output script /
       `/root/racktables-credentials.txt`
   - Wizard otomatis membuat schema database & menulis `secret.php`
   - Tunggu sampai muncul halaman "congrats" (instalasi selesai)

### 3. Amankan File Konfigurasi (WAJIB Setelah Wizard Selesai)

Wizard membuat `secret.php` dengan permission longgar (writable) supaya
bisa ditulis — **setelah instalasi selesai, kunci file ini**:

```bash
sudo chmod 440 /var/www/html/racktables/wwwroot/inc/secret.php
sudo chown www-data:www-data /var/www/html/racktables/wwwroot/inc/secret.php
```

### 4. Login & Ganti Password Admin

1. Buka `http://<IP-SERVER>/`
2. Login: `admin` / (password kosong secara default)
3. **SEGERA** atur password baru:
   `Configuration > User management > admin > Change password`
4. Hapus file kredensial: `sudo rm /root/racktables-credentials.txt`

## Membuat Rack & Objek Pertama

1. **Buat Rack**: menu `Rackspace > Add rack` — isi nama rack, jumlah
   unit (biasanya 42U), lokasi
2. **Tambahkan Object** (server/switch/PDU/dll): menu `Objects > Add
   object` — pilih tipe, nama, lalu assign ke rack & posisi unit lewat
   halaman rack
3. **Tambahkan IP**: menu `IPv4 space` — buat network block, assign IP
   ke object

Untuk 170 server & 4 rack Bos, ini cocok untuk dokumentasi cepat posisi
fisik tiap server di tiap rack.

## Verifikasi Instalasi

```bash
sudo systemctl status apache2 mariadb

# Cek log jika ada masalah
sudo tail -f /var/log/apache2/racktables-error.log
```

## Troubleshooting Umum

| Masalah | Solusi |
|---|---|
| Wizard step "database connection" gagal | Cek kredensial di `/root/racktables-credentials.txt`, pastikan MariaDB aktif (`systemctl status mariadb`) |
| "secret.php not writable" saat wizard | Cek permission: `sudo chmod 666 .../wwwroot/inc/secret.php` sementara, lalu kunci lagi setelah selesai |
| Halaman blank/500 error | Cek `php -m \| grep -E "mysql\|gd\|ldap\|snmp"` semua ekstensi terinstall, cek `apache2ctl configtest` |
| Wizard bilang "database sudah ada tabel" | Database bukan kosong — drop & buat ulang, atau pakai database name baru |

## Keamanan — Wajib Dilakukan Setelah Instalasi

- [ ] `chmod 440` file `secret.php` setelah wizard selesai (lihat Step 3)
- [ ] Ganti password `admin` default (password kosong) segera
- [ ] Jangan expose port 80 langsung ke internet tanpa reverse proxy +
  HTTPS/TLS, atau batasi via VPN/firewall
- [ ] Backup database (`mysqldump racktables_db`) secara berkala
- [ ] Update RackTables mengikuti rilis resmi (cek changelog untuk
  security fix)

## Referensi Resmi

- Repo resmi RackTables: https://github.com/RackTables/racktables
- Dokumentasi/Wiki: https://wiki.racktables.org/
- Instalasi manual lengkap: https://wiki.racktables.org/index.php?title=Installation

## Lisensi

MIT (untuk script tutorial ini) — RackTables sendiri berlisensi
GPLv2. Silakan digunakan dan dimodifikasi bebas.
