#!/bin/bash
# Demo de la presentacion: respaldo, contenido de B2, perdida de un archivo y recuperacion.
set -a; source /etc/restic/env; set +a
F=/home/nprado/datos/documentos/doc5.bin
BAK=/root/doc5.bak   # copia mientras dura la demo; solo se borra si el hash coincide
V=$'\e[1;32m'; R=$'\e[1;31m'; A=$'\e[1;36m'; G=$'\e[2m'; N=$'\e[0m'

titulo() { clear; echo; echo "${A}  PASO $1 · $2${N}"; echo "${G}  ────────────────────────────────────────────${N}"; echo; }
# descarta las teclas presionadas mientras el paso trabajaba, para que no salten la pausa
seguir() { while read -rs -t 0.1 -n 1000 _; do :; done; echo; read -rsp "${G}  [Enter] para continuar${N}" _; echo; }
ok()     { echo "  ${V}✔${N} $*"; }
mal()    { echo "  ${R}✘${N} $*"; }

titulo 1 "Respaldo automático (lo que hace cron a las 2:00 a. m.)"
L0=$(wc -l < /var/log/backup.log)
echo "  Respaldando /home/nprado/datos ..."; echo
T0=$(date +%s)
/root/backup.sh; RC=$?
NUEVO=$(tail -n +"$((L0 + 1))" /var/log/backup.log)
grep -q "\[LOCAL\] OK" <<< "$NUEVO" && ok "Copia en disco local" || mal "Copia en disco local"
grep -q "\[B2\] OK"    <<< "$NUEVO" && ok "Copia en Backblaze B2 (nube)" || mal "Copia en Backblaze B2 (nube)"
grep -q "no errors were found" <<< "$NUEVO" && ok "Verificación restic check: sin errores"
echo; [ "$RC" -eq 0 ] && echo "  ${V}RESPALDO OK${N} en $(( $(date +%s) - T0 )) s · aviso enviado por correo" \
                       || echo "  ${R}RESPALDO CON ERRORES${N} (ver /var/log/backup.log)"
seguir

titulo 2 "Qué hay en la nube"
restic -r "$REPO_B2" snapshots --latest 1 --json | python3 -c '
import json,sys; s=json.load(sys.stdin)[-1]
print("  Último respaldo en B2:", s["short_id"], "·", s["time"][:19].replace("T"," "))'
echo; echo "  Archivos dentro del respaldo (descifrados con la contraseña):"
restic -r "$REPO_B2" ls latest --long 2>/dev/null | awk '$1 ~ /^-/ { s=$4; u=s>=1048576 ? sprintf("%.0f MiB",s/1048576) : s>=1024 ? sprintf("%.0f KiB",s/1024) : s " bytes"; printf "    %-50s %10s\n", $NF, u }'
seguir

titulo 3 "Simular la pérdida de un archivo"
ORIG=$(sha256sum "$F" | cut -d' ' -f1)
echo "  Huella (sha256) de doc5.bin:"; echo "    ${G}$ORIG${N}"; echo
mv "$F" "$BAK"
mal "doc5.bin fue eliminado"; echo
echo "  Archivos que quedan en documentos/:"; ls /home/nprado/datos/documentos | sed 's/^/    /'
seguir

titulo 4 "Recuperar el archivo desde Backblaze B2"
rm -rf /tmp/rest; T0=$(date +%s)
echo "  Descargando y descifrando doc5.bin desde la nube ..."; echo
restic -q -r "$REPO_B2" restore latest --target /tmp/rest --include "$F" > /dev/null
NEW=$(sha256sum "/tmp/rest$F" 2>/dev/null | cut -d' ' -f1)
echo "  Huella original:   ${G}$ORIG${N}"
echo "  Huella recuperada: ${G}${NEW:-(no se pudo recuperar)}${N}"; echo
if [ -n "$NEW" ] && [ "$ORIG" = "$NEW" ]; then
  mv "/tmp/rest$F" "$F" && rm -f "$BAK"
  ok "${V}RECUPERACIÓN IDÉNTICA${N} en $(( $(date +%s) - T0 )) s: el archivo volvió bit a bit"
else
  mv "$BAK" "$F"
  mal "${R}NO COINCIDE${N}: se devolvió el archivo original"
fi
chown nprado:nprado "$F"; rm -rf /tmp/rest
echo
