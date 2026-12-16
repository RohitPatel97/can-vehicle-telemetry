"""Compare Classic CAN loopback and direct injection with an identical injected clock."""
import argparse
import json
import socket
import struct
import subprocess
import time
from contextlib import ExitStack
from pathlib import Path

import cantools

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "replay"
CAN = struct.Struct("=IB3x8s")
ID = 0x321
GOLDEN = bytes.fromhex("2A 39 30 84 F0 37 03 BE")


def frame(seq):
    payload = bytes([seq]) + GOLDEN[1:7]
    crc = 255
    for byte in payload:
        crc ^= byte
        for _ in range(8):
            crc = ((crc << 1) ^ (0x1D if crc & 128 else 0)) & 255
    return payload + bytes([crc ^ 255])


def transport(stack, interface):
    # Refuse physical adapters. Never transmit the fixture on a real bus.
    info = json.loads(subprocess.check_output(["ip", "-j", "-d", "link", "show", "dev", interface]))
    if info[0]["linkinfo"]["info_kind"] != "vcan":
        raise ValueError("requires a virtual CAN device")
    rx, tx = [stack.enter_context(socket.socket(socket.AF_CAN, socket.SOCK_RAW, socket.CAN_RAW))
              for _ in range(2)]
    for sock in (rx, tx):
        sock.settimeout(2)
        sock.bind((interface,))

    def exchange(data):
        tx.send(CAN.pack(ID, 8, data))
        can_id, size, received = CAN.unpack(rx.recv(CAN.size))
        if can_id != ID or size != 8:
            raise ValueError((can_id, size))
        return received

    return exchange


def evaluate(trace):
    src = "".join(f"{r['arrival_ms']} {r['payload']}\n" for r in trace)
    lines = subprocess.check_output([OUT / "receiver"], input=src, text=True).splitlines()
    if len(lines) != len(trace):
        raise ValueError("incomplete receiver output")
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--interface", default="vcan0")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "first-difference.json").unlink(missing_ok=True)
    subprocess.run(["cc", "-std=c11", "-Wall", "-Wextra", "-Werror", "-Iinclude",
                    "tests/replay_receiver.c", "src/receiver.c", "src/protocol.c",
                    "-o", OUT / "receiver"], cwd=ROOT, check=True)
    msg = cantools.database.load_file(ROOT / "protocol/telemetry.dbc").get_message_by_frame_id(ID)
    assert msg.length == 8 and not msg.is_extended_frame and frame(42) == GOLDEN
    assert msg.decode(GOLDEN) == dict(Sequence=42, Speed=123.45, Coolant=92,
        Battery=14320, Charging=1, EngineRunning=1, Reserved=0, ApplicationCRC=190)
    # label, arrival, processing, payload, expected status/gap/accepted sequence/last good RX
    cases = [
        ("golden", 0xfffffff0, 0xfffffff0, GOLDEN, "ok,0,42,4294967280"),
        ("duplicate", 0xfffffff8, 0xfffffff9, GOLDEN, "sequence mismatch,0,-1,4294967280"),
        ("skip", 1, 2, frame(44), "sequence mismatch,0,-1,4294967280"),
        ("corrupt", 8, 10, frame(45)[:7] + bytes([frame(45)[7] ^ 1]), "crc mismatch,0,-1,4294967280"),
        ("queued", 30, 170, frame(45), "ok,0,45,30"),
        ("backlog", 110, 171, frame(46), "ok,0,46,110"),
        ("outage", 211, 212, frame(47), "ok,1,47,211"),
    ]
    direct, virtual = [], []
    with ExitStack() as stack:
        exchange = transport(stack, args.interface)
        for label, arrival, processed, data, _ in cases:
            row = dict(case=label, arrival_ms=arrival, processed_ms=processed, payload=data.hex())
            direct.append(row)
            start = time.monotonic_ns()
            captured = exchange(data)
            virtual.append(dict(row, payload=captured.hex(), send_ns=start, read_ns=time.monotonic_ns()))
    expected, actual = evaluate(direct), evaluate(virtual)
    report = [dict(virtual[i], direct=expected[i], socketcan=actual[i], expected=case[4])
              for i, case in enumerate(cases)]
    (OUT / "trace.json").write_text(json.dumps(report, indent=2))
    for i, row in enumerate(report):
        if expected[i] != cases[i][4] or actual[i] != expected[i] or row["payload"] != direct[i]["payload"]:
            (OUT / "first-difference.json").write_text(json.dumps(
                dict(input=direct[:i+1], observed=report[:i+1]), indent=2))
            raise SystemExit(f"first difference at {row['case']}")
    print("DBC and 7 direct/SocketCAN outcomes match, including uint32 rollover")


if __name__ == "__main__":
    main()
