# Hardware

## Car

VW Golf 7 Alltrack 2.0 TDI 4Motion DSG, model year 2020 (MQB platform).
The J533 gateway sits in the driver's footwell above the pedals, close to the
firewall. Its plug is usually red, sometimes black (20-pin, housing 8E0 972 420).

Access: remove the plastic panel under the steering wheel and reach up. The gateway
itself does not need to be removed.

## J533 20-pin connector (MQB)

Low and High of every network sit opposite each other (pin n and pin n+10).
Low wires are orange/brown.

| Pins (Low / High) | Network | Status |
|---|---|---|
| 1, 2 | +12 V permanent (terminal 30) | from Jestex pinout and harness label |
| 3 | LIN (battery sensor J367) | from Jestex pinout |
| 5 / 15 | Convenience CAN (Komfort) | confirmed by harness label |
| 6 / 16 | Powertrain CAN (Antrieb) | 6 from Jestex, 16 derived – verify |
| 7 / 17 | Extended CAN (ACC radar, camera) | confirmed by harness label and openpilot wiki |
| 8 / 18 | Cluster / chassis CAN (Kombi / Fahrwerk) | confirmed by harness label; content to verify |
| 10 / 20 | Infotainment CAN | 20 from Jestex, 10 derived – verify |

All MQB CAN buses are expected to run at 500 kbit/s (verify on first connection).

Before connecting anything, with the car off and asleep: measure about **60 Ω**
between High and Low of each pair (two 120 Ω terminators in parallel).

## Harness

An off-the-shelf MQB "gateway extension / splitter" harness (male + female plug,
20 wires 1:1) with twisted-pair breakouts. Breakouts typically exist for 5/15, 7/17
and 8/18; the powertrain pair 6/16 is soldered on by hand.

Unplug the gateway only while the car is asleep (locked for 10+ minutes), otherwise
other modules store "lost communication" faults. Clear them afterwards.

## CAN HAT

Waveshare 2-CH CAN FD HAT, MCP2518FD controllers, isolated transceivers.

| Channel | SPI | Interrupt | Interface | Bus |
|---|---|---|---|---|
| CAN_0 | SPI0 CE0 | GPIO25 | `can_pohon` | powertrain (6/16) |
| CAN_1 | SPI1 CE0 (GPIO18) | GPIO24 | `can_kombi` | cluster (8/18) |

Jumpers: logic level **3.3 V**, **120 Ω terminators off**.

The HAT's 8–28 V input is not used to power the Pi; sources disagree on whether it
can supply a Raspberry Pi reliably. A separate 12→5 V converter powers the Pi and the
HAT takes 5 V from the Pi header.

## Power

```
J533 pin 1 (+12 V permanent) ── fuse 3 A ── delay-off relay (COM→NO) ── 12→5 V converter ── Pi
ignition-switched fuse (add-a-fuse) ──────── relay trigger input
ground ── body bolt
```

- Delay relay mode: closed while the trigger is present, opens a set time after it
  disappears, stays closed if the trigger returns during the delay (e.g. mode P-17
  on common 12 V multifunction relay modules). About 10 minutes.
- Measure the relay module's standby current with ignition off (target: a few mA).
  If it is higher, power the module through two diodes from ignition and from its
  own relay output, so it switches itself off completely.
- The Pi does not shut itself down; after ignition off it finishes and uploads the
  recording, syncs and waits for the relay to cut power. The root filesystem is
  read-only (overlay), so a hard power cut is safe.

## Cooling

A bare Pi 3B under full load reaches 80 °C in about 90 seconds at room temperature
and throttles. Use a heatsink or an aluminium case acting as one.
