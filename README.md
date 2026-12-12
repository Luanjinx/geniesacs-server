# NetSpeed GenieACS Server Setup (`genieacs-server/`)

Paket instalasi dan konfigurasi mandiri **GenieACS (TR-069 / CWMP + NBI API + FS + UI)** untuk dipasang di **STB Armbian (`arm64`)** maupun **VPS Ubuntu/Debian (`amd64`)**, siap diintegrasikan dengan billing **NetSpeed**.

## Daftar File

- `genieacs.env.example` — Template konfigurasi port (`7547`, `7557`, `7567`, `3000`), MongoDB, dan logging.
- `systemd/` — Unit service `systemd` (`genieacs-cwmp`, `genieacs-nbi`, `genieacs-fs`, `genieacs-ui`).
- `install.sh` — Installer otomatis Node.js 20 LTS, MongoDB, GenieACS, user/direktori, dan `systemd`.
- `status.sh` — Script cepat untuk mengecek status service, port listening, dan koneksi NBI API.

---

## 1. Instalasi Langkah demi Langkah

1. Salin folder `genieacs-server/` ke STB Armbian atau VPS Ubuntu/Debian Anda (misal ke `/root/genieacs-server`).
2. Jalankan installer sebagai `root`:
   ```bash
   cd /root/genieacs-server
   chmod +x install.sh status.sh
   sudo bash install.sh
   ```
3. Cek status semua service dan port:
   ```bash
   sudo bash status.sh
   ```
4. Buka Web UI GenieACS pertama kali di browser:
   ```text
   http://IP_SERVER_ANDA:3000
   ```
   *(Ikuti wizard awal GenieACS untuk membuat akun admin UI pertama.)*

---

## 2. Pengamanan Firewall & Reverse Proxy

Jangan biarkan port NBI (`7557`) terbuka bebas ke internet publik tanpa pembatasan.

### Contoh UFW Firewall (Ubuntu/Debian/Armbian)
```bash
# Port CWMP (7547) harus bisa diakses oleh ONT/CPE pelanggan
sudo ufw allow 7547/tcp

# Port File Server (7567) jika ONT menarik firmware/config dari GenieACS
sudo ufw allow 7567/tcp

# Port NBI API (7557): batasi HANYA dari IP server Laravel NetSpeed
sudo ufw allow from IP_SERVER_LARAVEL to any port 7557 proto tcp

# Port UI (3000): batasi hanya dari IP admin/VPN atau akses lewat Nginx HTTPS
sudo ufw allow from IP_ADMIN_ANDA to any port 3000 proto tcp
```

### Opsional: Reverse Proxy Nginx untuk NBI / UI
Jika ingin mengakses UI atau NBI via domain + HTTPS (misal `acs.netspeed.id`):
```nginx
server {
    listen 80;
    server_name acs.netspeed.id;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```
*(Gunakan `certbot --nginx -d acs.netspeed.id` untuk mengaktifkan HTTPS.)*

---

## 3. Menghubungkan ke Backend Laravel NetSpeed

1. Buka **Admin Panel NetSpeed** → **Pengaturan Sistem** → tab **GenieACS** (atau melalui aplikasi **NetSpeed Admin** → **Pengaturan → GenieACS (TR-069)**).
2. Aktifkan **Integrasi GenieACS (TR-069)**.
3. Isi **URL Server NBI API GenieACS** dengan alamat server GenieACS port `7557`, contoh:
   - Jika satu jaringan lokal / VPN: `http://10.10.10.2:7557` atau `http://127.0.0.1:7557`
   - Jika lewat IP publik VPS: `http://IP_VPS_GENIEACS:7557`
4. Isi **URL CWMP / ACS (Opsional)**, contoh: `http://IP_SERVER_GENIEACS:7547` (digunakan untuk konfigurasi TR-069 di ONT pelanggan).
5. Simpan pengaturan, lalu buka menu **GenieACS / ONT** di Admin Panel atau aplikasi mobile untuk memverifikasi perangkat ONT yang terhubung.

---

## 4. Troubleshooting Umum

- **Service tidak mau start / restart terus:**
  Cek log detail dengan:
  ```bash
  sudo journalctl -u genieacs-cwmp -n 50 --no-pager
  sudo journalctl -u genieacs-nbi -n 50 --no-pager
  ```
- **MongoDB gagal di STB Armbian (`Illegal instruction` / tidak ada AVX):**
  Beberapa STB ARM lama (atau CPU tanpa instruksi tertentu untuk MongoDB 7.0) membutuhkan MongoDB versi `4.4` / `5.0` atau paket `mongodb` bawaan distro. Jika `mongodb-org` gagal, instal MongoDB versi 4.4/5.0 atau jalankan MongoDB di container/server terpisah lalu arahkan `GENIEACS_MONGODB_CONNECTION_URL` di `/opt/genieacs/genieacs.env`.
- **Laravel tidak bisa konek ke `http://IP:7557`:**
  1. Pastikan `GENIEACS_NBI_INTERFACE=0.0.0.0` di `/opt/genieacs/genieacs.env` lalu `sudo systemctl restart genieacs-nbi`.
  2. Pastikan port `7557/tcp` diizinkan dari IP server Laravel pada UFW/firewall VPS/STB.
  3. Tes langsung dari server Laravel: `curl -i http://IP_GENIEACS:7557/devices/?limit=1`.
- **ONT belum muncul di GenieACS:**
  Pastikan pada konfigurasi TR-069 di ONT:
  - ACS URL mengarah ke `http://IP_GENIEACS:7547`
  - Port `7547/tcp` terbuka di firewall & router menuju server GenieACS.
