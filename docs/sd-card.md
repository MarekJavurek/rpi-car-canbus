# SD card layout

The card is split into three partitions. Recordings live on their own partition, so
they can never fill up the system, and the root can later become read-only.

| Partition | Size | Filesystem | Mounted at | Content |
|---|---|---|---|---|
| p1 | 512 MB | FAT32, label `bootfs` | `/boot/firmware` | firmware, kernel, `config.txt`, `cmdline.txt` |
| p2 | 8 GB | ext4, label `rootfs` | `/` | Raspberry Pi OS + carcan (about 3 GB used) |
| p3 | rest of the card (about 50 GB on a 64 GB card) | ext4, label `data`, no reserved blocks | `/data` | recordings, session counter, upload state |

## Why this layout

- **A full `/data` never breaks the system.** The recorder deletes the oldest files
  when `/data` gets low, but even if it fills up, the OS keeps running.
- **Ready for a read-only root.** In the last phase the root becomes read-only and only
  `/data` stays writable (see [ROADMAP.md](../ROADMAP.md)).
- **8 GB root is plenty.** About 3 GB is used today, and a read-only root does not grow.
  The root partition sits in front of `/data`, so enlarging it later would mean moving
  `/data`. That is why the size is decided up front.
- **Space for recordings.** About 50 GB holds roughly 450 hours of driving even at the
  high estimate of 110 MB/h for both buses.

## fstab

All partitions are referenced by PARTUUID (`<disk-id>-01`, `-02`, `-03`):

```
PARTUUID=<disk-id>-01  /boot/firmware  vfat  defaults          0  2
PARTUUID=<disk-id>-02  /               ext4  defaults,noatime  0  1
PARTUUID=<disk-id>-03  /data           ext4  defaults,noatime,nofail,x-systemd.device-timeout=10s  0  2
```

`nofail`: if `/data` cannot be mounted, the Pi still boots and stays reachable over
Wi-Fi. The recorders and the uploader do not start in that case: `carcan-session.service`
and `carcan-upload.service` require the `/data` mount (`RequiresMountsFor=/data`) and
every recorder requires the session service, so nothing is written onto the root
partition by mistake.

## How the card was made

The 64 GB card was cloned from the running system on the old card, with the new card
in a USB reader. Check the device name with `lsblk` first: everything on it is erased.

```sh
DEV=/dev/sda      # the new card in the USB reader
NEW=/mnt/sdclone

wipefs -a $DEV
sfdisk $DEV <<EOF
label: dos
unit: sectors
start=16384,    size=1048576,  type=c
start=1064960,  size=16777216, type=83
start=17842176, type=83
EOF
mkfs.vfat -F 32 -n bootfs ${DEV}1
mkfs.ext4 -L rootfs ${DEV}2
mkfs.ext4 -L data -m 0 ${DEV}3

mkdir -p $NEW/boot $NEW/root $NEW/data
mount ${DEV}1 $NEW/boot; mount ${DEV}2 $NEW/root; mount ${DEV}3 $NEW/data

rsync -rt --modify-window=2 /boot/firmware/ $NEW/boot/
rsync -aHAXx --numeric-ids --exclude='/data/*' --exclude=$NEW / $NEW/root/
rsync -aHAX --numeric-ids /data/ $NEW/data/
```

- `sfdisk` gives the new card a random disk ID, so the old and the new card never get
  mixed up. Run the rsync commands twice; the second pass picks up files that changed
  during the first one. Exit code 24 ("some files vanished") is harmless; it comes from
  temporary files, for example during an apt update.
- Then point the new card at its own partitions: take the new ID from
  `blkid -s PTUUID -o value $DEV`, replace the old ID in `$NEW/boot/cmdline.txt`
  (`root=PARTUUID=…-02`) and in `$NEW/root/etc/fstab`, and add the `/data` line above.
- Unmount, power off, put the new card into the Pi. Keep the old card as a backup.

## Checks after boot

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTUUID,MOUNTPOINTS
df -h / /boot/firmware /data
systemctl --failed
```
