#!/usr/bin/env bash
set -u

echo "============================================================"
echo " Status Layanan GenieACS - NetSpeed"
echo "============================================================"

SERVICES=(mongod mongodb genieacs-cwmp genieacs-nbi genieacs-fs genieacs-ui)
for svc in "${SERVICES[@]}"; do
  if systemctl list-unit-files | grep -q "^${svc}\.service"; then
    STATE="$(systemctl is-active "${svc}" 2>/dev/null || true)"
    printf " %-18s : %s\n" "${svc}" "${STATE}"
  fi
done

echo ""
echo "--- Port Aktif (7547 CWMP, 7557 NBI, 7567 FS, 3000 UI) ---"
if command -v ss >/dev/null 2>&1; then
  ss -tulpn | grep -E ':(7547|7557|7567|3000)\b' || echo "Belum ada port GenieACS yang listening."
elif command -v netstat >/dev/null 2>&1; then
  netstat -tulpn | grep -E ':(7547|7557|7567|3000)\b' || echo "Belum ada port GenieACS yang listening."
else
  echo "Perintah 'ss' / 'netstat' tidak tersedia."
fi

echo ""
echo "--- Cek Koneksi NBI API (http://127.0.0.1:7557) ---"
if command -v curl >/dev/null 2>&1; then
  HTTP_CODE="$(curl -sS -o /dev/null -w "%{http_code}" --max-time 5 "http://127.0.0.1:7557/devices/?limit=1" || echo "000")"
  if [[ "${HTTP_CODE}" == "200" ]]; then
    echo "NBI API OK (HTTP ${HTTP_CODE}) - Siap dihubungkan ke Laravel NetSpeed."
  else
    echo "NBI API belum merespons normal (HTTP ${HTTP_CODE}). Cek: journalctl -u genieacs-nbi -n 30"
  fi
else
  echo "Perintah 'curl' tidak tersedia."
fi
