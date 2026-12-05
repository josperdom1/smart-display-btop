# btop on a tiny USB display

A **btop**-styled dashboard for USB smart screens such as the Turing Smart
Screen / UsbPCMonitor (3.5"), running on Linux, with first-class **Omarchy**
integration.

![The btop panel on the 3.5" display](docs/preview.png)

These displays are not monitors: they are smart screens that receive
software-rendered images. On Windows they only worked with the vendor's
application; here they are driven by the open source
[`turing-smart-screen-python`](https://github.com/mathoudebine/turing-smart-screen-python)
driver plus a custom theme.

- **Nothing needs to be flashed.** The wire protocol has already been
  reverse engineered.
- **Performance:** ~5-6 FPS, plenty for metrics that change every second.
- **Optional extra:** ARGB fan control for the motherboard, using OpenRGB
  and liquidctl.

---

## 1. Identify the display

First, work out what you are talking to. Plug the display in and run:

```bash
lsusb | grep 1a86
```

```
Bus 001 Device 042: ID 1a86:5722 QinHeng Electronics UsbMonitor
```

That line tells you everything:

| Value | Meaning |
|---|---|
| `1a86` | QinHeng / WCH, the maker of the **CH552T** microcontroller |
| `5722` | The chip in **USB monitor** mode, not a plain serial port |
| `UsbMonitor` | The product string comes from the firmware |
| `USB35INCHIPSV2` | The serial number identifies the sub-revision |

The kernel binds it to a CDC-ACM serial port:

```bash
ls -l /dev/ttyACM*
```

A `HELLO` handshake then returns the model and the resolution. It is 6 bytes
with the value `69`, and the reply is 6 identical bytes:

| Reply | Model | Native resolution |
|---|---|---|
| `01 01 01 01 01 01` | UsbPCMonitor 3.5" | 320×480 (portrait) |
| `02 02 02 02 02 02` | UsbPCMonitor 5" | 480×800 (portrait) |
| `03 03 03 03 03 03` | UsbPCMonitor 7" | 600×1024 (portrait) |

```python
import serial
s = serial.Serial("/dev/ttyACM0", 115200, timeout=1, rtscts=True)
s.write(bytes([69] * 6))          # HELLO
print(list(s.read(6)))             # -> [1, 1, 1, 1, 1, 1]
```

### How the protocol works

This is not video: it is a **framebuffer pushed over the serial port**.

| Bytes 0-4 | Byte 5 | Bytes 6+ |
|---|---|---|
| Encoded rectangle (X1,Y1 → X2,Y2) | Command ID | Payload |

| ID | Command | What it does |
|---|---|---|
| 69 | `HELLO` | Asks for the model and resolution |
| 101 | `RESET` | Reboots the device (the serial port changes) |
| 102 | `CLEAR` | Clears the screen |
| 108/109 | `SCREEN_OFF` / `SCREEN_ON` | Backlight |
| 110 | `BRIGHTNESS` | Brightness 0-100 |
| 121 | `SET_ORIENTATION` | Portrait / landscape |
| 197 | `DISPLAY_BITMAP` | Sends a full RGB565 frame |

Frames are **RGB565 little-endian** (5 bits red, 6 green, 5 blue), sent in
chunks of 8 scanlines with a short pause in between: the CH552T only has a
2-4 KB internal buffer, and pushing everything at once corrupts the image.

---

## 2. Installation

On Arch / Omarchy:

```bash
git clone https://github.com/josperdom1/smart-display-btop
cd smart-display-btop
./install.sh                 # display dashboard only
./install.sh --with-rgb      # also install the ARGB fan control
```

The installer:

1. clones the upstream driver and applies the patches in `patches/`
2. copies the `btop` theme and the helper tools from `tools/`
3. creates the virtualenv with the Python dependencies
4. installs the udev rule so the display is reachable without root
5. installs the systemd user units and the helper commands
6. reads the SMBIOS once so the theme can show the hardware model

To remove it again:

```bash
./uninstall.sh --with-rgb
```

### Access to the serial port

The udev rule that gets installed is:

```
ACTION=="add", SUBSYSTEMS=="usb|tty", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="5722", MODE="0660", GROUP="uucp", TAG+="uaccess", SYMLINK+="usbmonitor"
```

`uaccess` grants access to the logged-in user, and the `/dev/usbmonitor`
symlink avoids depending on the port number, which changes whenever the
display resets itself.

> **The rule file must be numbered lower than `70-uaccess.rules`.** This is
> the single most annoying gotcha of the whole setup, and it cost a couple of
> hours to track down.
>
> udev runs the builtins in the order the rules added them, and systemd's
> `systemd` builtin resets the device node afterwards — wiping the ACL that
> `uaccess` had just set. A rule in `99-foo.rules` is therefore applied too
> late and the user ends up with no access at all, with no error message.
> The symptom is `Permission denied` on `/dev/ttyACM0` even though the rule
> matches and the symlink appears.
>
> That is also why the OpenRGB rules live in `60-openrgb.rules`: they grant
> `uaccess` to the Gigabyte RGB controller the same way.
>
> The rule ships as `udev/60-usbmonitor.rules` for exactly this reason.

---

## 3. The `btop` theme

`theme/btop/` is a custom theme, **480×320 landscape**, using the same visual
language as btop.

```
┌─ CPU ──────────────┐ ┌─ GPU ──────────────┐
│ Intel Core i5-14600K│ │ AMD Radeon RX 5700 XT│
│ 16%                │ │ 0%                   │
│ 2.88 GHz      76°C │ │ 0.05GHz         56°C│
│ ▁▂▃▄▅▆▇█▇▅▃▂▁      │ │ ▓░░░░░░░░░░░░░░░░░ │
├─ MEM ──────────────┤ ├─ TOP ──────────────┤
│ Corsair CMH64GX5...│ │ CPU%          MEM   │
│ 14%                │ │  5  python 101M │
│ 9.0G/62.6G         │ │  0  steamwebhelp 461M│
│ ▓▓░░░░░░░░░░░░░░░  │ │ Gigabyte B760M01:20:46
│ DDR5-4800 · 2x32GiB│ │                    │
└────────────────────┘ └────────────────────┘
```

### Type scale

The panel is 3.5" (about 88×59 mm), so **one pixel is roughly 0.18 mm**.
Below 12 px the text is unreadable at arm's length:

| Element | Size |
|---|---|
| Section label (CPU, GPU, MEM, TOP) | 20 px bold |
| Big figure (percentage) | 40 px bold |
| Hardware model | 14 px |
| Values (GHz, °C, G) | 16 px |
| Processes | 16 px |
| Secondary text | 12-13 px |

### The custom sensors

`tools/hwinfo.py` reads the SMBIOS once (it needs root) and stores
`hardware.json`; the theme reads it from there. It adds sensors the upstream
driver does not have:

| Sensor | Returns |
|---|---|
| `HwCpuModel` | `Intel Core i5-14600K` |
| `HwCpuSpec` | `14C/20T` |
| `HwGpuModel` | `AMD Radeon RX 5700 XT` (live, via `pyamdgpuinfo`) |
| `HwGpuClock` / `HwGpuVram` | GPU core clock and VRAM used/total |
| `HwRamModel` / `HwRamSpec` | `Corsair CMH64GX5M2B5600C40`, `DDR5-4800 · 2x32 GiB` |
| `HwBoardModel` | `Gigabyte B760M DS3H` |
| `HwMemUsage` | `9.0G/62.6G` |
| `HwUptime` | `01:20:46` |
| `TopProc1`…`TopProc4` | the heaviest processes, with %CPU and memory |

### Switching themes

```bash
omarchy-display-theme              # lists the ~60 upstream themes and lets you pick
omarchy-display-theme btop         # apply one
omarchy-display-preview            # preview in the browser
```

The preview runs a **second instance in `SIMU` mode** alongside the real one
and serves the current frame at <http://localhost:5678>. To let both run at
the same time, `library/config.py` accepts a `TURING_CONFIG` environment
variable (patch `0002-config-env-var.patch`).

---

## 4. Two traps in the theme engine

If you want to tweak the theme, these two things will cost you time if you
do not know about them.

**1. Every widget only sends its own rectangle to the screen.**
Whatever is drawn later *erases* what was there before. Widget rectangles
must therefore not overlap: the `X` of a right-aligned text has to start
after the label on its left.

```yaml
# wrong: the right-aligned text eats the label
CPU_LABEL:    {X: 12,  Y: 34}
HwCpuModel:   {X: 12,  Y: 35, WIDTH: 296, ALIGN: right}

# right: the region starts where the label ends
CPU_LABEL:    {X: 12,  Y: 34}
HwCpuModel:   {X: 52,  Y: 35, WIDTH: 256, ALIGN: right}
```

**2. The `INTERVAL` of each sub-stat defaults to `0` in `default.yaml`, and
the scheduler skips every stat with a zero interval.**
If a value is missing (the CPU percentage, say), check that your section
actually sets `INTERVAL:`:

```yaml
CPU:
  PERCENTAGE:
    INTERVAL: 1     # <- without this, the CPU percentage never shows up
```

Also note that a widget's `Y` is the **top edge of the glyphs** (PIL's `lt`
anchor), not the baseline.

---

## 5. Omarchy integration

Everything is installed as systemd *user* units, so it starts with the
session:

| Unit | Purpose |
|---|---|
| `turing-display.service` | pushes the dashboard to the display |
| `omarchy-sleep-watch.service` | restores the hardware after waking up |

On suspend, the board's firmware resets the RGB Fusion controller and the
USB display may re-enumerate on a different port. The watcher listens for
logind's `PrepareForSleep` signal and runs the scripts in
`~/.config/omarchy/hooks/sleep-resume.d/`:

```bash
~/.config/omarchy/hooks/sleep-resume.d/display   # restart the monitor
~/.config/omarchy/hooks/sleep-resume.d/rgb       # recolour the fans
```

In the Omarchy menu: *Trigger → Hardware → Smart Display*.

---

## 6. Extra: ARGB fan control

The **Gigabyte B760M DS3H** exposes its RGB Fusion controller (an **ITE
IT5701** chip) over USB HID. On Windows that was RGB Fusion; on Linux:

- **OpenRGB** sees it as `B760M DS3H`, with the `D_LED`, `LED_C1` and
  `PCI-E Accent` zones
- **liquidctl** talks to the Fusion's 8 channels directly

```bash
omarchy-rgb 8600CC          # case fans and board
omarchy-rgb 8600CC --ram    # memory as well
```

OpenRGB runs as a user service and its GUI appears in the Omarchy bar as a
tray icon, so the full control is one click away.

Two details that cost time:

- The ARGB zone ships with **0 LEDs**, so it stays dark until it is given a
  size. Overcounting is harmless: the extra addresses go to LEDs that are
  not there.
- The `IT5701` **resets to fixed blue on suspend**, which is why there is a
  `sleep-resume.d/rgb` hook.

---

## 7. Troubleshooting

| Symptom | Likely cause |
|---|---|
| `lsusb` does not show `1a86:5722` | the display is not connected, or it is a different model (Waveshare, GUITION, AX206... are not supported) |
| `Permission denied` opening `/dev/ttyACM0` | the udev rule is missing or in the wrong place: it must be `60-usbmonitor.rules`, not `99-`. See [above](#access-to-the-serial-port) |
| The service dies when the display is unplugged | it should not: the unit uses `Restart=always`, so it waits for the screen to come back |
| The screen stays black after a replug | the CH552T sometimes needs a real power cycle: unplug it from the case *and* the USB port, wait a few seconds, and plug it back in |
| The image comes out corrupted | frames are being pushed too fast; reduce the chunk size or the `INTERVAL` |
| The CPU percentage never appears | the section is missing `INTERVAL:` in the theme |
| The display works but is rotated | the sub-revision is not 3.5": check the `HELLO` reply |
| The service will not start | `journalctl --user -u turing-display.service -f` |

---

## 8. Credits and licence

This repository contains work built on top of other people's projects. The
details are in [NOTICE.md](NOTICE.md).

- **Driver and theme engine:** [turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python)
  by Matthieu Houdebine and contributors (GPL v3.0)
- **RGB control:** [OpenRGB](https://github.com/CalcProgrammer1/OpenRGB) and
  [liquidctl](https://github.com/liquidctl/liquidctl)

Everything in this repository is published under the **GNU GPL v3.0**, the
same licence the upstream project requires, so it can be combined with it.

## Licence

```
GNU GENERAL PUBLIC LICENSE Version 3
```

See [LICENSE](LICENSE).
