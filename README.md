# dms-orbiscreen

A [Dux Modular Shell](https://github.com/duxlabs-dev/dux-shell) (DMS) plugin for managing [Orbiscreen](https://github.com/JonasNowak/orbiscreen) virtual secondary displays directly from the bar and DMS Settings.

Built with the same composite daemon + bar-widget + settings architecture as [dms-magic-options](https://github.com/JonasNowak/dms-magic-options).

## What it adds

- **Bar status pill** with a live status ring (muted when stopped, secondary when daemon is waiting for a client, primary when streaming to a tablet).
- **Interactive side-attachment diagram** in the popout — click **Left**, **Right**, **Top**, or **Bottom** to immediately snap the virtual EVDI output onto that edge of your primary display in `niri` without restarting the stream.
- **Display controls**: resolution presets (including OnePlus Pad Go 2 7:5 presets and standard 16:9 / 16:10 modes) + custom `WxH`, refresh rate (`30`/`60`/`90`/`120 Hz`), fallback refresh rate, fractional scale, rotation (`0°`/`90°`/`180°`/`270°`), and edge alignment (`Center`/`Start`/`End`).
- **Stream controls**: bitrate slider (`5–100 Mbps`), encoder/codec selection (`x264`, `auto`, `vaapi`, `nvenc`, `hevc-auto`, `hevc-vaapi`, `hevc-nvenc`, `hevc-x265`), capture backend, signaling port, and mDNS toggle.
- **Smart apply**: changing position, alignment, scale, or rotation applies live through `niri msg output` without disconnecting your tablet; changing `orbiscreen.toml` parameters writes the file atomically and restarts `orbiscreen.service` only when the config actually changed.

## Install

```sh
git clone https://github.com/JonasNowak/dms-orbiscreen ~/.config/dms/plugins/orbiscreen
```

Then in DMS: **Settings → Plugins → Scan**, enable **Orbiscreen**, add the widget in **Settings → Bar widgets**, and reload with `dms restart`.

## Requirements

- DMS 2.0.0 or newer
- `orbiscreen` installed on `PATH` or at `~/.local/bin/orbiscreen` with `orbiscreen.service` user unit
- `python3` (stdlib only, no third-party packages)
- `evdi` kernel module (`options evdi initial_device_count=1`) for virtual displays on `niri`
- `niri` (`niri msg`) for dynamic output positioning, scale, and rotation

## How it works

- `OrbiscreenDaemon.qml` polls `screen-config.sh status` every 4 s, publishes live status to the bar widget via DMS plugin state, applies `orbiscreen.toml` + `orbiscreen.service` changes when settings update, and automatically snaps the EVDI output to the configured side whenever it connects.
- `screen-config.sh` + `orbiscreen-helper.py` discover the EVDI DRM connector via `/sys/class/drm/card*-*` (`evdi` driver), query `orbiscreen` (`/health`, `/api/info`) and `niri msg -j outputs`, write `~/.config/orbiscreen/orbiscreen.toml` atomically, and compute exact gapless logical coordinates using niri's actual post-scale/post-transform dimensions.
- `OrbiscreenWidget.qml` renders the bar icon pill and quick popout (interactive attachment map, power toggle, resolution, refresh rate, bitrate slider, and expandable advanced section).
- `OrbiscreenSettings.qml` provides the full DMS Settings page (Display, Position & Attachment, Encoding & Stream, Service & Network).

## Files

```
plugin.json              plugin manifest
OrbiscreenWidget.qml     bar pill (dual-display icon + status ring) and popout
OrbiscreenDaemon.qml     status polling + smart apply + auto-snap on EVDI connect
OrbiscreenSettings.qml   full settings page
StartupCheck.qml         dependency check (python3 + orbiscreen)
screen-config.sh         status / apply / layout / restart entrypoint
orbiscreen-helper.py     stdlib-only TOML, systemd, HTTP status & niri layout backend
assets/orbiscreen-icon.svg  compact bar widget iconogram
```
