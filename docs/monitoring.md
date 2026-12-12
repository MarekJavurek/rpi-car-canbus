# Pi health in Home Assistant

[rpi-mqtt-monitor](https://github.com/hjelev/rpi-mqtt-monitor) publishes CPU load,
temperature, throttling/under-voltage, Wi-Fi signal, disk and memory usage over MQTT
with Home Assistant discovery, so the Pi appears as a device in HA.

Manual, non-interactive install (as root):

```sh
cd /root
git clone https://github.com/hjelev/rpi-mqtt-monitor.git
cd rpi-mqtt-monitor
python3 -m venv rpi_mon_env
rpi_mon_env/bin/pip install -r requirements.txt
cp src/config.py.example src/config.py
printf '#!/bin/sh\ncd /root/rpi-mqtt-monitor && exec /root/rpi-mqtt-monitor/rpi_mon_env/bin/python /root/rpi-mqtt-monitor/src/rpi-cpu2mqtt.py "$@"\n' \
  > /usr/local/bin/rpi-mqtt-monitor && chmod +x /usr/local/bin/rpi-mqtt-monitor
sed -e 's|WorkingDirectory=.*|WorkingDirectory=/root/rpi-mqtt-monitor/|' \
    -e 's|User=YOUR_USER|User=root|' \
    -e 's|ExecStart=.*|ExecStart=/root/rpi-mqtt-monitor/rpi_mon_env/bin/python /root/rpi-mqtt-monitor/src/rpi-cpu2mqtt.py --service|' \
    -e 's|Environment=.*|Environment=HOME=/root|' \
    rpi-mqtt-monitor.service > /etc/systemd/system/rpi-mqtt-monitor.service
systemctl daemon-reload && systemctl enable rpi-mqtt-monitor
```

Then enter the MQTT broker address, user and password yourself:

```sh
rpi-mqtt-monitor -c        # arrows, Enter to edit, s = save, q = quit
systemctl restart rpi-mqtt-monitor
```

Use a dedicated Home Assistant user for the Pi (local access only, not admin).

Useful extra sensors in `src/config.py`: `rpi_power_status`, `wifi_signal`,
`wifi_signal_dbm`, `sys_clock_speed`, `swap`, `local_ipv4`, `apt_updates` and
`use_availability` (shows "unavailable" in HA while the car is off).

## APT upgrade button

`carcan-commands.service` adds two entities to the same Home Assistant device
(matched by the hostname):

| Entity | Where in HA | What it does |
|---|---|---|
| **APT upgrade** (button) | Controls | starts `carcan-apt-upgrade.service` |
| **APT upgrade status** (sensor) | Diagnostic | `running` / `done` / `rebooting` / `error`, attributes: start and end time, number of packages, message |

The upgrade runs without any questions: `apt-get update`, then `full-upgrade` that
answers yes to everything and keeps the current version of locally changed config
files, then `autoremove` and `clean`. If a package that needs a reboot was upgraded
(kernel, firmware, libc, systemd), the Pi reboots by itself. Otherwise the number of
packages still waiting (normally 0) is published straight to rpi-mqtt-monitor's
`rpi-MQTT-monitor/<hostname>/apt_updates` topic, so the "APT Updates" count refreshes
right away without restarting the monitor (override with `CARCAN_APT_COUNT_TOPIC`).
No packages, no reboot.

A second press while an upgrade is running is ignored. Log:

```sh
journalctl -u carcan-apt-upgrade -e
CARCAN_APT_DRY_RUN=1 /opt/carcan/bin/carcan-apt-upgrade    # dry run: changes nothing, never reboots
```

Use the button at home, with the Pi on stable power. If the delay relay cuts the power
in the middle of an upgrade, the system can end up half-upgraded. Once the root is
read-only (last phase of the [roadmap](../ROADMAP.md)), the upgrade will have to make it
writable first.

## Wi-Fi test button

Measures the way recordings travel home, from wherever the Pi is (best: in the car at
the usual parking spot). `carcan-commands.service` adds a **Wi-Fi test** button and these
sensors to the same device:

| Sensor | What it is |
|---|---|
| Wi-Fi test upload / download | speed to and from the NAS share, Mbit/s |
| Wi-Fi test ping router / ping NAS | average round trip, ms |
| Wi-Fi test packet loss | worst of the two pings, % |
| Wi-Fi test signal | Wi-Fi signal during the test, dBm |
| Wi-Fi test status (diagnostic) | `running` / `done` / `error`; attributes: SSID, band, channel frequency, link bitrates, jitter, loss per target, size of the test file, interface used for the speed test |

How it measures (`carcan-wifitest.service`, about 30 s):

1. Wi-Fi link details from `iw dev wlan0 link`.
2. 20 pings each to the router and to the NAS, forced over Wi-Fi (`ping -I wlan0`).
3. Mounts the NAS share exactly like the uploader (SMB, no client cache), writes a
   temporary random file for about 8 s, reads it back for about 8 s and deletes it.

The speed test takes the uploader's lock, so it never runs during an upload. It follows
the normal route to the NAS: with Ethernet plugged in it measures Ethernet and the
status says so; unplug the cable to test Wi-Fi. The result sensors keep the last values,
so their history in Home Assistant compares different places and days.

```sh
journalctl -u carcan-wifitest -e
systemctl start carcan-wifitest     # same as pressing the button
```
