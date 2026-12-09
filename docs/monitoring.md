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
