# Upload to the NAS and status in Home Assistant

`carcan-upload` starts as soon as a network connection comes up (NetworkManager
dispatcher script, i.e. seconds after the car joins the home Wi-Fi) and, as a
fallback, every minute (`carcan-upload.timer`, counted from the end of the previous
run). Runs never overlap: systemd runs the service only once at a time and the
program holds a lock.
The NAS is only reachable at home, so a NAS that answers is how the Pi knows it is
home. Away from home each run gives up within 3 seconds and writes nothing.

## Verified copy

For each finished recording, oldest first:

1. SHA-256 of the file on the Pi.
2. Copy with `rsync --fsync` (temporary hidden name, renamed when complete).
3. Read the copy back from the NAS (share mounted with `cache=none`, so the data
   really comes from the NAS) and compute SHA-256 again.
4. Only if both match: write `<file>.sha256` next to it and delete the file on the Pi.
   On a mismatch the NAS copy is deleted and the file stays in the car.

What does not fit into the time the Pi stays powered is sent next time; files are
never deleted from the car before they are verified on the NAS. Every copy can be
re-checked on the NAS at any time:

```sh
cd trips && sha256sum -c *.sha256
```

Each file crosses the network twice (copy + read-back). Over Ethernet a 20 MB file
takes about 6 s in total.

## NAS setup

- A share of its own for the recordings (e.g. `carcanbus`).
- A dedicated user with read/write access to that share only and no access to
  anything else on the NAS: the login is stored in the car.

On the Pi (as root), settings in `/etc/carcan/carcan.env`:

```sh
NAS_SHARE=//<nas-ip>/carcanbus
NAS_DIR=
NAS_CREDENTIALS=/etc/carcan/nas.cred
```

Create the credentials file yourself (asks for user and password, password hidden):

```sh
bash -c 'umask 077; read -rp "NAS user: " u; read -rsp "NAS password: " p; echo; printf "username=%s\npassword=%s\n" "$u" "$p" > /etc/carcan/nas.cred && echo done'
```

## Home Assistant

Status goes to `carcan/recorder/state` (retained) with MQTT discovery; HA creates a
device "Car" (rename it in HA, or set `CARCAN_DEVICE_NAME`) with diagnostic sensors:
recordings waiting in the car (count, MB), last upload (time, files, MB), last upload
result, free space for recordings, power-on session.

## Operation

```sh
systemctl list-timers carcan-upload.timer
journalctl -u carcan-upload -n 20
systemctl start carcan-upload      # run now
```
