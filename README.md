# CAN vehicle telemetry

A C11 codec packs speed, coolant temperature and battery voltage into an eight-byte
Classic CAN frame. A C++17 simulator injects faults. The STM32F446RE adapter sends
accepted readings to UART and records why other frames were rejected.

[Open the published demo](https://rohitpatel97.github.io/can-vehicle-telemetry/) or open
[the local replay](demo/index.html) for the latest captured results. The
[Windows desktop guide](desktop/README.md) covers installation and presentation mode.

## Decode one frame

With Python 3.10+ and no third-party packages, run these commands from the project root.

```sh
python scripts/analyze_frames.py "2A 39 30 84 F0 37 03 BE"
python -m unittest discover -s tests
```

Expect sequence 42, 123.45 km/h, 92 °C and 14.32 V. Change the final byte to 00 to see a CRC failure.

## Build and inject a fault

Use CMake 3.20+ and a C11/C++17 toolchain.

```sh
cmake -S . -B build/host -DCMAKE_BUILD_TYPE=Release
cmake --build build/host --config Release --parallel
ctest --test-dir build/host -C Release --output-on-failure
./build/host/telemetry_sim --frames 8 --fault crc --fault-at 3
python scripts/create_demo.py --build-dir build/host
```

Multi-configuration builds put the executable under `Release/`. With a CRC fault,
frame 3 fails validation. Frame 4 establishes a new sequence baseline and frame 5
resumes UART output. The final command rebuilds the replay from executable output.

## Receiver rules

- The ISR timestamps frames in a 16-slot queue. Foreground code checks gaps in
  arrival order and defers the wall clock check until it drains pending traffic.
- Poll before the unsigned age can wrap. Once observed, a timeout remains active
  across a full tick cycle until a frame passes every check.
- A sequence gap changes the baseline without refreshing the last accepted time.

December 16 host verification passed nine protocol cases, 15 HAL mock cases, six
simulator modes and 24 Python tests. Hardware timing and bus signaling remain open.

[Frame layout and C API](REFERENCE.md#wire-protocol) · [Test cases](docs/test-cases.md) ·
[Demo guide](docs/demo-walkthrough.md) · [Hardware checklist](docs/hardware-validation.md) ·
[Integration example](examples/stm32f446re/main_integration_example.c) · [MIT license](LICENSE)

## Replay through Linux SocketCAN

With a C compiler, Python 3.12, `iproute2` and the `vcan` module on Linux,
install `python3 -m pip install cantools==40.7.1` in a virtual environment.
Create a disposable interface once with `sudo ip link add dev vcan0 type vcan`
and `sudo ip link set vcan0 up`. Run `python3 scripts/socketcan_replay.py`.
The sender refuses physical interfaces. Remove the temporary device with
`sudo ip link del vcan0` when finished.

[The DBC](protocol/telemetry.dbc) defines the layout. The C receiver enforces
CRC, sequence and timeout policy. `build/replay/trace.json` records status,
gap before processing, accepted sequence (−1 on rejection) and last accepted
arrival in milliseconds. The clock crossing zero is injected. Actual send
and receive timestamps use the host monotonic clock in nanoseconds.
An RX gap over 100 ms counts even if the next frame recovers. Processing
delay alone does not. On divergence `first-difference.json` keeps the
shortest failing prefix. Virtual loopback does not measure bus timing.
