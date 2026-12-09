#!/opt/carcan/venv/bin/python
"""Self-test of the CAN toolchain on the virtual bus vcan0 (no hardware needed).

Checks python-can send/receive, cantools DBC decoding and a UDS request
(ReadDataByIdentifier 0xF190, VIN) over kernel ISO-TP against a fake ECU.
"""
import threading, time, can, cantools, isotp, udsoncan
from udsoncan.client import Client
from udsoncan.connections import IsoTPSocketConnection

IF = "vcan0"
ok = True

# 1) python-can: send and receive a frame
with can.Bus(channel=IF, interface="socketcan", receive_own_messages=True) as bus:
    bus.send(can.Message(arbitration_id=0x123, data=bytes([0xDE, 0xAD, 0xBE, 0xEF]), is_extended_id=False))
    m = bus.recv(timeout=1.0)
    r = m is not None and m.arbitration_id == 0x123 and bytes(m.data) == b"\xde\xad\xbe\xef"
    print("python-can   send/recv:", "OK" if r else "FAIL"); ok &= r

# 2) cantools: decode with a DBC (test message)
dbc = """VERSION ""
BO_ 291 Test_01: 4 Vector__XXX
 SG_ Rpm : 0|16@1+ (0.25,0) [0|16383.75] "rpm" Vector__XXX
 SG_ Temp : 16|8@1+ (1,-40) [-40|215] "degC" Vector__XXX
"""
db = cantools.database.load_string(dbc, "dbc")
dec = db.decode_message(0x123, bytes([0xD0, 0x07, 0x82, 0x00]))
r = abs(dec["Rpm"] - 500.0) < 0.01 and dec["Temp"] == 90
print("cantools     DBC decode:", "OK" if r else "FAIL", dec); ok &= r

# 3) udsoncan over ISO-TP: a fake ECU answers 22 F1 90 (VIN)
VIN = b"TESTVIN1234567890"
def fake_ecu(stop):
    s = isotp.socket(); s.set_opts(txpad=0xAA)
    s.bind(IF, isotp.Address(isotp.AddressingMode.Normal_11bits, rxid=0x7E0, txid=0x7E8))
    s.settimeout(0.2)
    while not stop.is_set():
        try:
            req = s.recv()
        except Exception:
            continue
        if req[:3] == b"\x22\xf1\x90":
            s.send(b"\x62\xf1\x90" + VIN)
    s.close()
stop = threading.Event(); t = threading.Thread(target=fake_ecu, args=(stop,), daemon=True); t.start()
time.sleep(0.3)
cfg = dict(udsoncan.configs.default_client_config)
cfg["data_identifiers"] = {0xF190: udsoncan.AsciiCodec(17)}
conn = IsoTPSocketConnection(IF, isotp.Address(isotp.AddressingMode.Normal_11bits, txid=0x7E0, rxid=0x7E8))
try:
    with Client(conn, config=cfg, request_timeout=2) as c:
        resp = c.read_data_by_identifier(0xF190)
        vin = resp.service_data.values[0xF190]
        r = vin == VIN.decode()
        print("udsoncan     UDS 22 F190 over ISO-TP:", "OK" if r else "FAIL", vin); ok &= r
finally:
    stop.set(); t.join(1)

print("RESULT:", "ALL OK" if ok else "SOMETHING FAILED")
raise SystemExit(0 if ok else 1)
