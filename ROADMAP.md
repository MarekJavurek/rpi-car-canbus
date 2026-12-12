# Roadmap

## Done

- [x] Raspberry Pi OS Lite 64-bit (Debian 13 trixie) on a Pi 3B, updated
- [x] Pi health in Home Assistant via rpi-mqtt-monitor ([docs](docs/monitoring.md))
- [x] Stress test: power supply OK; without a heatsink 80 °C in ~90 s and throttling
- [x] CAN toolchain: can-utils, Python venv (python-can, cantools, udsoncan, can-isotp)
- [x] Self-test on virtual CAN `vcan0`, including a UDS request over ISO-TP
- [x] MCP2518FD overlays for both HAT channels, stable names `can_powertrain` / `can_cluster`
- [x] Trip recorder: systemd service per bus, listen-only, `candump` → zstd files, tested on vcan ([docs](docs/recorder.md))
- [x] Upload at home: verified copy (SHA-256 read-back) to a NAS share, status to Home Assistant ([docs](docs/upload.md))
- [x] Upload starts when Wi-Fi connects (NetworkManager dispatcher), 1-minute timer as fallback
- [x] `install.sh` reproduces all of the above on a fresh card
- [x] 64 GB card: 8 GB system + ~50 GB `/data` partition, cloned from the running system ([docs](docs/sd-card.md))
- [x] "APT upgrade" button in Home Assistant: non-interactive upgrade, reboots when needed ([docs](docs/monitoring.md#apt-upgrade-button))

## Hardware

- [ ] HAT: jumper logic to 3.3 V, 120 Ω terminators off, mount on a powered-off Pi
- [ ] Check that `can_powertrain` and `can_cluster` appear after boot (`ip -br link`)
- [ ] J533 extension harness; solder the powertrain pair 6/16
- [ ] Multimeter (car off): ~60 Ω between High and Low of each pair; 12 V on pin 1/2
- [ ] Verify derived pins (16, 10) and bus speed 500 kbit/s
- [ ] Car power: add-a-fuse on an ignition fuse → delay-off relay (~10 min) → 12→5 V converter → Pi
- [ ] Measure the relay module's standby current
- [ ] Heatsink / aluminium case
- [ ] Optional: USB GPS

## Software

- [x] "Wi-Fi test" button in Home Assistant: ping, packet loss, upload/download speed to the NAS ([docs](docs/monitoring.md#wi-fi-test-button))
- [ ] Run the Wi-Fi test with the Pi in the car at the usual parking spot
- [ ] Home Assistant add-on in this repo (`repository.yaml` + add-on folder): watches the NAS share,
      computes trip summaries, car sensors; shares DBC and decoding code with the Pi (Python package)
- [ ] Trip database with real timestamps (InfluxDB/PostgreSQL) and Grafana
- [ ] Read-only root filesystem (overlay); the `/data` partition stays writable – enable last
- [ ] First drives listen-only, then enable UDS queries
- [ ] Find DIDs for DPF, AdBlue and DSG: record the powertrain bus while reading the
      same values with a scan tool over OBD
- [ ] Verify engine/DSG answer UDS requests sent directly on the powertrain bus
      (fallback: a third channel on the diagnostic CAN)
- [ ] Decoding and analysis tools for the homelab (cantools + opendbc DBC + own findings)
