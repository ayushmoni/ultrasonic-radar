# AEGIS-X

A radar made from one ultrasonic sensor on a servo. An Arduino sweeps the sensor and measures distances, and a desktop display turns the echoes into tracked targets that you can lock on to and follow.

You don't need the hardware to try it. With no Arduino plugged in, the display runs a simulation.

![The display locked on to a target in simulation mode](docs/tracking.png)

*Simulation mode, locked on to target T4. The servo stops its full sweep and scans only the red window.*

## What it does

- Sweeps 150° and draws what it finds on a live radar screen
- Rejects false echoes: two pings must agree before a reading counts
- Groups echoes into targets and estimates each one's position, speed, direction and size
- Locks on to a target you click, and aims ahead of it if it is moving
- Warns you when something comes closer than a distance you set
- Records readings to CSV and saves screenshots

## Try it without hardware

1. Install [Processing 4](https://processing.org/download).
2. Open `radar_display/radar_display.pde`. The other tabs open with it.
3. Press **Run**, then click a target or press **A** to track automatically.

## Build it

You need an Arduino Uno or Nano, an HC-SR04 ultrasonic sensor, an SG90 servo and jumper wires. Mount the sensor on the servo arm.

| Part    | Pin        | Arduino  |
|---------|------------|----------|
| HC-SR04 | Trig       | D10      |
| HC-SR04 | Echo       | D11      |
| Servo   | Signal     | D12      |
| Both    | VCC / GND  | 5V / GND |

1. Upload `radar_arduino/radar_arduino.ino` with the Arduino IDE. It uses the standard Servo library.
2. Close the Arduino Serial Monitor, because only one program can use the port.
3. Run the display. It finds the Arduino and switches from simulation to the live radar.

If the Arduino restarts when the servo moves, power the servo from a separate 5V supply and connect the grounds.

## How it works

```mermaid
flowchart LR
  A[HC-SR04 and servo] --> B[Arduino firmware]
  B -- "angle, distance" --> C[Group echoes]
  C --> D[Track targets]
  D --> E[Radar display]
  D -- "aim correction" --> B
```

1. **Measure.** The firmware pings twice at each angle. If the two distances differ by more than 4 cm, a third ping decides. The speed of sound is set from the room temperature (`TEMP_C`).
2. **Group.** Echoes at neighbouring angles and similar distances become one object. A single echo on its own is dropped as noise.
3. **Track.** Each object is matched to a known target by where that target should be by now. An alpha-beta filter smooths its position and estimates its velocity.
4. **Lock.** The servo scans a narrow window around the target, and the display keeps sending corrected aim.

The simulator runs a copy of the firmware's logic in a made-up room, so the tracker can be tested without wiring anything.

## Code map

| File | Job |
|------|-----|
| `radar_arduino/radar_arduino.ino` | Firmware: servo, pings, lock window, serial commands |
| `radar_display/radar_display.pde` | Main loop, settings, keyboard and mouse |
| `radar_display/link.pde` | USB serial link and reconnecting |
| `radar_display/tracker.pde` | Echoes to targets, speed, size, type |
| `radar_display/targeting.pde` | Lock-on, auto-track, lost targets |
| `radar_display/sim.pde` | Simulated firmware and room |
| `radar_display/render.pde`, `ui.pde` | Radar screen, panels and buttons |
| `radar_display/store.pde`, `sound.pde` | Saved settings, CSV, screenshots, beeps |

## Controls

| Input | Action |
|-------|--------|
| Click / right-click | Lock on / unlock |
| Scroll, `+` `-` | Change range |
| `A` | Auto-track |
| `N` or `Tab` | Next target |
| `U` | Unlock |
| `1` to `5` | Ignore humans, static, small, walls, moving |
| `[` `]` | Sweep speed |
| `P` / `M` | Pause / sound |
| `L` / `S` | Record CSV / screenshot |
| `D` | Simulation on or off |
| `H` | All controls |

## Limits

- **Object types are guesses.** HUMAN, WALL and SMALL come from size and movement. One ultrasonic sensor can't see what something is.
- **Angles are rough.** The sensor's beam is about 15° wide, so distance is much more precise than direction.
- **It is slow.** At the default speed a sweep takes about 5 seconds in the simulation, so fast objects can be missed.
- **Some things are hard to hear.** Soft or angled surfaces can send back little or no echo.

## Made with AI

The code in this project was written with AI coding tools.

---

By [Ayush Moni](https://ayushmoni.in), AI & ML student at SRM Institute of Science and Technology.
