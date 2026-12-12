# Trip recorder

Every CAN interface gets its own recorder (`carcan-recorder@<iface>.service`).
systemd starts it as soon as the interface appears (udev rule), so with the HAT
mounted `can_powertrain` and `can_cluster` are recorded from boot without any setup.

## What it does

1. Configures the interface: 500 kbit/s, **listen-only** (the Pi never transmits,
   not even acknowledgements), automatic restart after bus-off.
2. Writes every frame in candump log format into a zstd file, in chunks of 256 kB:
   each chunk is appended as a complete zstd frame and synced to the card.
3. When the bus has been silent for 60 s (car asleep), it closes the file and waits
   for traffic again. One file = one period of bus activity on one bus.
4. On shutdown (SIGTERM) it closes the current file properly.

## Files

```
/data/carcan/trips/s00012_20261209T071530Z_can_powertrain.log.zst
                    │      │                 └ interface
                    │      └ time of the first frame (UTC)
                    └ session = Pi power-on counter
```

- The Pi has no real-time clock. Until the time is synced (Wi-Fi at home, later
  possibly from the car's own clock on CAN) the wall-clock time can be wrong; the
  session number always gives the correct order.
- A file that was being written during a power cut is repaired and renamed to
  `*_partial.log.zst` on the next start. Only the last chunk is lost (at most 256 kB
  of log, a few seconds at full bus load).
- While free space on `/data` is below 500 MB, the oldest recordings are deleted.
- `/data` is a separate partition ([SD card layout](sd-card.md)). If it is not mounted,
  the recorders do not start, so nothing is ever written onto the system partition.

## Reading a recording

```sh
zstdcat FILE | head                              # (1765264530.123456) can_powertrain 0FD#A1B2...
zstdcat FILE | canplayer -I - can_powertrain=vcan0    # replay onto a virtual bus
```

Python (python-can):

```python
import io, subprocess, can
raw = subprocess.run(["zstdcat", path], capture_output=True, text=True).stdout
for msg in can.CanutilsLogReader(io.StringIO(raw)):
    print(msg.timestamp, hex(msg.arbitration_id), msg.data.hex())
```

## Operation

```sh
systemctl status 'carcan-recorder@*'
journalctl -u carcan-recorder@can_powertrain -f
ls -lh /data/carcan/trips
```

Settings (bitrate, listen-only, idle timeout, minimum free space) can be overridden
in `/etc/carcan/carcan.env`, see [config/carcan.example.env](../config/carcan.example.env).

## Test without hardware

```sh
sudo /opt/carcan/tests/recorder_test.sh
```

Checks exact frame counts across two segments, a clean stop in the middle of
traffic and recovery after a simulated power cut, on a virtual CAN bus.
