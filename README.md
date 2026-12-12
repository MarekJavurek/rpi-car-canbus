# rpi-car-canbus

Raspberry Pi CAN logger for a VW MQB car (Golf 7 Alltrack 2.0 TDI DSG, 2020), tapped
at the **J533 gateway** instead of the OBD port. It records the raw CAN traffic of
every drive, queries engine and DSG data over UDS, and sends the results home to a
homelab and to Home Assistant.

> Work in progress. See [ROADMAP.md](ROADMAP.md) for what is done and what is next.

## Why J533 and not OBD

The OBD port on MQB cars sits behind the gateway, which acts as a firewall: nothing
is broadcast there, you can only ask. At the J533 connector you can listen to the
buses themselves (powertrain, convenience, extended, cluster, infotainment) and see
every message at its full rate, and still send diagnostic (UDS) requests.

## Hardware

| Part | Notes |
|---|---|
| Raspberry Pi 3B (or newer) | 1 GB RAM is enough; it only records and queries |
| Waveshare 2-CH CAN FD HAT (MCP2518FD) | two CAN channels on separate SPI buses |
| J533 extension harness with breakouts | 20-pin MQB gateway plug (8E0 972 420) |
| Ignition-triggered delay-off relay, 12→5 V converter, add-a-fuse | power on with ignition, off ~10 min after |
| microSD, 64 GB (High Endurance recommended) | constant writes in a hot car; separate `/data` partition, see [docs/sd-card.md](docs/sd-card.md) |

Details, pinout and wiring: [docs/hardware.md](docs/hardware.md).

## Buses used

| Interface | J533 pins (Low/High) | Content |
|---|---|---|
| `can_powertrain` | 6 / 16 | engine, DSG, ABS/ESP, steering; UDS queries to engine and DSG |
| `can_cluster` (instrument cluster / chassis) | 8 / 18 | odometer, fuel level, range, warnings, trip computer |

Interface names are fixed by a udev rule, so they never swap at boot.

## Install

On a fresh Raspberry Pi OS Lite (64-bit):

```sh
sudo apt-get install -y git
git clone https://github.com/MarekJavurek/rpi-car-canbus.git
cd rpi-car-canbus
sudo ./install.sh
sudo reboot
```

The installer is idempotent. It installs `can-utils`, a Python venv in `/opt/carcan/venv`
(python-can, cantools, udsoncan, can-isotp), configures the HAT in
`/boot/firmware/config.txt`, installs the udev rule and runs a self-test on a virtual
CAN bus (`vcan0`). Options: `--no-upgrade`, `--no-test`.

Before mounting the HAT: set the logic level jumper to **3.3 V** and **disable the
120 Ω terminators** (the car's buses are already terminated).

## Recordings

Each bus is recorded by its own systemd service from boot, listen-only, into
zstd-compressed candump logs in `/data/carcan/trips`, one file per period of bus
activity. Details: [docs/recorder.md](docs/recorder.md).

`/data` is its own partition on the SD card (8 GB system, the rest for recordings), so
recordings can never fill up the system. Layout and how to set it up:
[docs/sd-card.md](docs/sd-card.md).

## Upload home

At home the Pi copies finished recordings to a NAS share, verifies every copy by
reading it back and comparing SHA-256, and only then deletes it from the car. Its
status appears in Home Assistant over MQTT. Details: [docs/upload.md](docs/upload.md).

## Configuration and secrets

Copy [`config/carcan.example.env`](config/carcan.example.env) to `/etc/carcan/carcan.env`
(`chmod 600`) and fill in MQTT and upload settings. Real credentials, SSH keys,
VIN and recorded drives (which include GPS and driving behaviour) are never
committed; see [.gitignore](.gitignore).

## Safety

- Listen-only by default. UDS queries use only service 0x22 (ReadDataByIdentifier);
  nothing is ever written, coded or flashed.
- The J533 12 V supply is permanent (terminal 30); the Pi must be switched off by the
  delay relay or it will drain the battery.
- Do not route cables or mount the box in front of the driver's knee airbag panel.

## License

MIT
