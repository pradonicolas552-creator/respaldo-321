# Respaldo 3-2-1 en nube

Respaldo cifrado de un servidor Ubuntu con Restic: los datos originales, una copia en un segundo disco y otra en Backblaze B2.

## Archivos

| Archivo | Función |
| --- | --- |
| `backup.sh` | Respalda en local y en B2, limpia respaldos antiguos (7 diarios, 4 semanales), verifica y avisa por correo |
| `demo.sh` | Demostración paso a paso: respalda, retira un archivo, lo recupera desde B2 y compara su huella sha256 |
| `env.example` | Plantilla de configuración, sin credenciales |

## Requisitos

Restic, msmtp configurado en `/etc/msmtprc`, python3 (para la demo), un segundo disco montado en `/mnt/backup` y un bucket privado en Backblaze B2.

Las rutas de los datos (`/home/nprado/datos`) están escritas en los scripts; hay que cambiarlas para usarlos en otro servidor.

## Instalación (como root)

```bash
install -d -m 700 /etc/restic
install -m 600 env.example /etc/restic/env      # completar los valores
install -m 600 /dev/null /etc/restic/password   # escribir aquí la contraseña del repositorio
install -m 700 backup.sh demo.sh /root/
source /etc/restic/env
restic -r "$REPO_LOCAL" init
restic -r "$REPO_B2" init
```

Programación diaria a las 2:00 a. m. (`crontab -e`):

```
0 2 * * * /usr/bin/flock -n /var/lock/backup.lock /root/backup.sh
```

El servidor debe estar encendido a esa hora: cron no recupera las ejecuciones perdidas.

## Seguridad

Las credenciales de B2, la contraseña de Restic y la configuración del correo se guardan solo en el servidor. Sin la contraseña no se puede recuperar ningún respaldo, así que conviene guardar una copia fuera del servidor.
