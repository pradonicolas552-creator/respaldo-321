#!/bin/bash
LOG=/var/log/backup.log
SRC=/home/nprado/datos
B2_HOST="${B2_HOST:-api.backblazeb2.com}"
B2_TIMEOUT="${B2_TIMEOUT:-1200}"  # B2 reintenta sin fin ante errores 403 (p. ej. tope de descarga diario); se corta a los 20 min
set -a; source /etc/restic/env; set +a

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

QUEUE=/var/spool/backup-mail
START=$(date +%s)
L0=$(wc -l < "$LOG" 2>/dev/null || echo 0)

# Envia un correo; si no hay red lo deja en cola para la siguiente ejecucion. Nunca falla.
send_or_queue() {
  if timeout 40 msmtp -t < "$1" >> "$LOG" 2>&1; then rm -f "$1"; log "AVISO ENVIADO"
  else mkdir -p "$QUEUE"; mv "$1" "$QUEUE/$(date +%Y%m%d-%H%M%S)-$$.eml"; log "AVISO EN COLA (sin conexion al correo)"; fi
  return 0
}

flush_queue() {
  local f
  for f in "$QUEUE"/*.eml; do
    [ -e "$f" ] || return 0
    timeout 40 msmtp -t < "$f" >> "$LOG" 2>&1 && { rm -f "$f"; log "AVISO PENDIENTE ENVIADO: ${f##*/}"; }
  done
  return 0
}

notify() {
  [ -n "$MAIL_TO" ] || return 0
  local f; f=$(mktemp)
  {
    echo "To: $MAIL_TO"; echo "From: $MAIL_TO"
    echo "Subject: [Respaldo 3-2-1] $1"
    echo "Content-Type: text/plain; charset=UTF-8"; echo
    echo "Servidor:  $(hostname)"
    echo "Fecha:     $(date "+%F %T")"
    echo "Duracion:  $(( $(date +%s) - START )) s"
    echo "Resultado: $1"; echo
    echo "Registro de esta ejecucion:"
    tail -n +"$((L0 + 1))" "$LOG" | grep -E "^[0-9]{4}-|snapshot [0-9a-f]+ saved|no errors were found"
  } > "$f"
  send_or_queue "$f"
}

backup_repo() {
  local name="$1" repo="$2" t=""
  [ "$name" = B2 ] && t="timeout $B2_TIMEOUT"
  log "[$name] iniciando respaldo"
  $t restic -r "$repo" backup "$SRC" >> "$LOG" 2>&1 || { log "ERROR [$name]: fallo el respaldo"; return 1; }
  $t restic -r "$repo" forget --keep-daily 7 --keep-weekly 4 --prune >> "$LOG" 2>&1 || { log "ERROR [$name]: fallo la retencion"; return 1; }
  $t restic -r "$repo" check >> "$LOG" 2>&1 || { log "ERROR [$name]: fallo la verificacion"; return 1; }
  log "[$name] OK"
}

ERR=0
log "=== INICIO DEL RESPALDO ==="

if mountpoint -q /mnt/backup; then
  backup_repo "LOCAL" "$REPO_LOCAL" || ERR=1
else
  log "ERROR: /mnt/backup no esta montado, se omite la copia local"
  ERR=1
fi

if getent hosts "$B2_HOST" > /dev/null; then
  backup_repo "B2" "$REPO_B2" || ERR=1
else
  log "ERROR: sin internet o DNS, se omite la copia en la nube"
  ERR=1
fi

if [ "$ERR" -eq 0 ]; then
  log "=== RESPALDO OK ==="
else
  log "=== RESPALDO CON ERRORES ==="
fi
RESULTADO=$([ "$ERR" -eq 0 ] && echo OK || echo "CON ERRORES")
flush_queue
notify "$RESULTADO"
exit "$ERR"
