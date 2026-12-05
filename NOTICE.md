# NOTICE

This repository contains work that builds on top of other people's projects.
It is not entirely the author's own code, and it is published under the same
licence that governs those dependencies.

## Upstream dependencies

### turing-smart-screen-python

The display driver, the theme engine and the bulk of the Python code come
from:

- **Project:** turing-smart-screen-python
- **Author:** Matthieu Houdebine (@mathoudebine) and contributors
- **URL:** https://github.com/mathoudebine/turing-smart-screen-python
- **Licence:** GNU GPL v3.0

`install.sh` clones that project and applies the patches in `patches/`:

| Patch | What it does |
|---|---|
| `0001-custom-sensors.patch` | adds the hardware-description sensors and the top-process slots to `library/sensors/sensors_custom.py` |
| `0002-config-env-var.patch` | lets `library/config.py` read the config file from the `TURING_CONFIG` environment variable, so a simulated display can run next to the real one |

Everything under `theme/`, `tools/`, `scripts/`, `systemd/`, `udev/`, `rgb/`
and `hooks/` is the author's own work, released under the same GPL v3.0 so it
can be combined with the upstream code.

### Hardware protocol

The wire protocol of these displays was reverse engineered by the community.
The primary description lives in the upstream project above; other write-ups
that helped confirm the details:

- <https://github.com/mathoudebine/turing-smart-screen-python>
- <https://github.com/pilahito/turing-smart-screen-linux>
- <https://github.com/DralaX666/TURMO-linux>

No code was copied from those other projects.

## Trademarks

Turing, TURZX, XuanFang, Kipye Qiye, WeAct, Gigabyte, Corsair and the other
product names mentioned here belong to their respective owners. This project
is an unofficial, independent tool and is not affiliated with, endorsed by or
supported by any of them.
