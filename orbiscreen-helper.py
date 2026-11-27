#!/usr/bin/env python3
"""Backend helper for dms-orbiscreen (stdlib only).

Handles:
  - EVDI DRM connector discovery via /sys/class/drm
  - Reading/writing ~/.config/orbiscreen/orbiscreen.toml atomically
  - Querying live status (systemd, orbiscreen HTTP /health & /api/info, niri outputs)
  - Computing exact logical coordinates and applying niri output layout
"""

from __future__ import annotations

import json
import os
import pathlib
import subprocess
import sys
import time
import urllib.error
import urllib.request

try:
    import tomllib
except ImportError:  # Python < 3.11 fallback
    tomllib = None

CONFIG_DIR = pathlib.Path.home() / ".config" / "orbiscreen"
CONFIG_PATH = CONFIG_DIR / "orbiscreen.toml"
SERVICE_NAME = "orbiscreen.service"

VALID_ENCODERS = {
    "auto",
    "nvenc",
    "vaapi",
    "x264",
    "hevc",
    "hevc-auto",
    "hevc-nvenc",
    "hevc-vaapi",
    "hevc-x265",
}
VALID_CAPTURES = {
    "auto",
    "evdi",
    "kwin-virtual",
    "screencopy",
    "portal",
    "mirror",
    "wlroots-virtual",
    "x11",
}
VALID_SIDES = {"left", "right", "top", "bottom"}
VALID_ALIGNS = {"center", "start", "end"}
VALID_TRANSFORMS = {"normal", "90", "180", "270"}


def clamp(val: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, val))


def parse_int(raw: str | None, default: int, lo: int, hi: int) -> int:
    if raw is None or raw == "":
        return default
    try:
        return clamp(int(float(raw)), lo, hi)
    except ValueError:
        return default


def parse_bool(raw: str | None, default: bool) -> bool:
    if raw is None or raw == "":
        return default
    return str(raw).strip().lower() in ("1", "true", "yes", "on")


def find_orbiscreen_bin() -> str | None:
    for candidate in (
        shutil_which("orbiscreen"),
        str(pathlib.Path.home() / ".local" / "bin" / "orbiscreen"),
        "/usr/local/bin/orbiscreen",
        "/usr/bin/orbiscreen",
    ):
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


def shutil_which(cmd: str) -> str | None:
    for directory in os.environ.get("PATH", "").split(os.pathsep):
        if not directory:
            continue
        full = os.path.join(directory, cmd)
        if os.path.isfile(full) and os.access(full, os.X_OK):
            return full
    return None


def run_cmd(args: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 127, "", str(exc)


def discover_evdi_connectors() -> list[tuple[str, bool]]:
    """Return [(connector_name, connected), ...] for EVDI DRM connectors."""
    drm_root = pathlib.Path("/sys/class/drm")
    results: list[tuple[str, bool]] = []
    if not drm_root.is_dir():
        return results
    for entry in sorted(drm_root.iterdir()):
        name = entry.name
        if "-" not in name or not name.startswith("card"):
            continue
        driver_link = entry / "device" / "driver"
        try:
            target = os.path.realpath(driver_link)
        except OSError:
            continue
        if "evdi" not in target.lower():
            continue
        connector = name.split("-", 1)[1]
        status_file = entry / "status"
        connected = False
        try:
            connected = status_file.read_text(encoding="utf-8").strip() == "connected"
        except OSError:
            pass
        results.append((connector, connected))
    return results


def read_config_toml() -> dict:
    defaults = {
        "display": {
            "width": 1680,
            "height": 1188,
            "refresh_rate_hz": 90,
            "target_refresh_hz": 90,
            "fallback_refresh_hz": 60,
        },
        "capture": {
            "preferred": "auto",
        },
        "encode": {
            "preferred_encoder": "x264",
            "bitrate_kbps": 50000,
        },
        "transport": {
            "signaling_port": 8788,
            "mdns_advertise": True,
        },
    }
    if not CONFIG_PATH.is_file():
        return defaults
    try:
        raw = CONFIG_PATH.read_text(encoding="utf-8")
        if tomllib is not None:
            parsed = tomllib.loads(raw)
        else:
            parsed = _parse_simple_toml(raw)
    except Exception:
        return defaults

    for section, sec_defaults in defaults.items():
        if isinstance(parsed.get(section), dict):
            for key, default_val in sec_defaults.items():
                if key in parsed[section]:
                    sec_defaults[key] = parsed[section][key]
    return defaults


def _parse_simple_toml(raw: str) -> dict:
    data: dict = {}
    section = None
    for line in raw.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1].strip()
            data.setdefault(section, {})
            continue
        if "=" in line and section:
            k, v = [p.strip() for p in line.split("=", 1)]
            if v.startswith('"') and v.endswith('"'):
                data[section][k] = v[1:-1]
            elif v in ("true", "false"):
                data[section][k] = v == "true"
            else:
                try:
                    data[section][k] = int(v)
                except ValueError:
                    data[section][k] = v
    return data


def format_config_toml(cfg: dict) -> str:
    d = cfg["display"]
    c = cfg["capture"]
    e = cfg["encode"]
    t = cfg["transport"]
    mdns = "true" if t["mdns_advertise"] else "false"
    return (
        "[display]\n"
        f"width = {int(d['width'])}\n"
        f"height = {int(d['height'])}\n"
        f"refresh_rate_hz = {int(d['refresh_rate_hz'])}\n"
        f"target_refresh_hz = {int(d['target_refresh_hz'])}\n"
        f"fallback_refresh_hz = {int(d['fallback_refresh_hz'])}\n"
        "\n"
        "[capture]\n"
        f"preferred = \"{c['preferred']}\"\n"
        "\n"
        "[encode]\n"
        f"preferred_encoder = \"{e['preferred_encoder']}\"\n"
        f"bitrate_kbps = {int(e['bitrate_kbps'])}\n"
        "\n"
        "[transport]\n"
        f"signaling_port = {int(t['signaling_port'])}\n"
        f"mdns_advertise = {mdns}\n"
    )


def write_config_if_changed(desired: dict) -> bool:
    """Write orbiscreen.toml atomically if settings differ. Return True if changed."""
    current = read_config_toml()
    if CONFIG_PATH.is_file() and current == desired:
        return False
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    text = format_config_toml(desired)
    tmp_path = CONFIG_PATH.with_suffix(".toml.tmp")
    tmp_path.write_text(text, encoding="utf-8")
    os.replace(tmp_path, CONFIG_PATH)
    return True


def query_http_json(port: int, path: str, timeout: float = 0.6) -> dict | None:
    url = f"http://127.0.0.1:{port}{path}"
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            if resp.status != 200:
                return None
            return json.loads(resp.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError):
        return None


def get_niri_outputs() -> dict | None:
    rc, out, _ = run_cmd(["niri", "msg", "-j", "outputs"], timeout=2.0)
    if rc != 0 or not out:
        return None
    try:
        data = json.loads(out)
        return data if isinstance(data, dict) else None
    except json.JSONDecodeError:
        return None


def get_systemd_state() -> str:
    rc, out, _ = run_cmd(["systemctl", "--user", "is-active", SERVICE_NAME], timeout=2.0)
    if out:
        return out.splitlines()[0].strip()
    return "active" if rc == 0 else "inactive"


def pick_outputs(niri_outputs: dict | None, evdi_connectors: list[tuple[str, bool]], preferred_primary: str = "") -> tuple[str | None, str | None]:
    """Return (evdi_output_name, primary_output_name)."""
    evdi_names = [name for name, _ in evdi_connectors]
    evdi_output: str | None = None
    if niri_outputs:
        for name in evdi_names:
            if name in niri_outputs:
                evdi_output = name
                break
    if evdi_output is None and evdi_names:
        evdi_output = evdi_names[0]

    primary: str | None = None
    if niri_outputs:
        if preferred_primary and preferred_primary in niri_outputs and preferred_primary not in evdi_names:
            primary = preferred_primary
        else:
            candidates = [k for k in niri_outputs.keys() if k not in evdi_names]
            edp = [k for k in candidates if k.startswith("eDP")]
            primary = edp[0] if edp else (candidates[0] if candidates else None)

    return evdi_output, primary


def cmd_status() -> int:
    cfg = read_config_toml()
    evdi_connectors = discover_evdi_connectors()
    evdi_present = len(evdi_connectors) > 0
    evdi_connected = any(conn for _, conn in evdi_connectors)

    systemd_state = get_systemd_state()
    port = int(cfg["transport"]["signaling_port"])
    health = query_http_json(port, "/health")
    info = query_http_json(port, "/api/info") if health else None

    running = bool(
        (health and health.get("status") == "ok") or systemd_state == "active"
    )
    active_clients = int((health or {}).get("active_clients") or 0)
    usb_devices = int((health or {}).get("usb_devices") or 0)

    niri_outputs = get_niri_outputs()
    niri_available = niri_outputs is not None
    evdi_out, primary_out = pick_outputs(niri_outputs, evdi_connectors)

    evdi_logical = None
    primary_logical = None
    if niri_outputs:
        if evdi_out and evdi_out in niri_outputs:
            evdi_logical = niri_outputs[evdi_out].get("logical")
            evdi_connected = True
        if primary_out and primary_out in niri_outputs:
            primary_logical = niri_outputs[primary_out].get("logical")

    live_width = int((info or {}).get("display_width") or cfg["display"]["width"])
    live_height = int((info or {}).get("display_height") or cfg["display"]["height"])
    live_fps = int((info or {}).get("refresh_hz") or cfg["display"]["refresh_rate_hz"])
    live_encoder = str(
        (health or {}).get("encoder")
        or (info or {}).get("encoder")
        or cfg["encode"]["preferred_encoder"]
    )
    live_codec = str((info or {}).get("codec") or ("hevc" if "hevc" in live_encoder else "h264"))

    payload = {
        "running": running,
        "systemdActive": systemd_state,
        "activeClients": active_clients,
        "usbDevices": usb_devices,
        "evdiPresent": evdi_present,
        "evdiConnected": evdi_connected,
        "evdiOutput": evdi_out,
        "primaryOutput": primary_out,
        "niriAvailable": niri_available,
        "configWidth": int(cfg["display"]["width"]),
        "configHeight": int(cfg["display"]["height"]),
        "configRefreshHz": int(cfg["display"]["refresh_rate_hz"]),
        "configFallbackHz": int(cfg["display"]["fallback_refresh_hz"]),
        "configBitrateMbps": max(1, round(int(cfg["encode"]["bitrate_kbps"]) / 1000)),
        "configEncoder": str(cfg["encode"]["preferred_encoder"]),
        "configCapture": str(cfg["capture"]["preferred"]),
        "configSignalingPort": port,
        "configMdns": bool(cfg["transport"]["mdns_advertise"]),
        "liveWidth": live_width,
        "liveHeight": live_height,
        "liveFps": live_fps,
        "liveEncoder": live_encoder,
        "liveCodec": live_codec,
        "evdiLogical": evdi_logical,
        "primaryLogical": primary_logical,
    }
    print(json.dumps(payload, separators=(",", ":")))
    return 0


def build_desired_config_from_env() -> dict:
    current = read_config_toml()
    width = parse_int(os.environ.get("ORBI_WIDTH"), int(current["display"]["width"]), 320, 7680)
    height = parse_int(os.environ.get("ORBI_HEIGHT"), int(current["display"]["height"]), 240, 4320)
    refresh = parse_int(os.environ.get("ORBI_REFRESH_HZ"), int(current["display"]["refresh_rate_hz"]), 1, 480)
    fallback = parse_int(
        os.environ.get("ORBI_FALLBACK_HZ"),
        int(current["display"]["fallback_refresh_hz"]),
        1,
        480,
    )
    bitrate_mbps = parse_int(
        os.environ.get("ORBI_BITRATE_MBPS"),
        max(1, round(int(current["encode"]["bitrate_kbps"]) / 1000)),
        1,
        100,
    )
    encoder = os.environ.get("ORBI_ENCODER", str(current["encode"]["preferred_encoder"])).strip().lower()
    if encoder not in VALID_ENCODERS:
        encoder = "x264"

    capture = os.environ.get("ORBI_CAPTURE", str(current["capture"]["preferred"])).strip().lower()
    if capture not in VALID_CAPTURES:
        capture = "auto"

    port = parse_int(
        os.environ.get("ORBI_SIGNALING_PORT"),
        int(current["transport"]["signaling_port"]),
        1024,
        65535,
    )
    mdns = parse_bool(os.environ.get("ORBI_MDNS"), bool(current["transport"]["mdns_advertise"]))

    return {
        "display": {
            "width": width,
            "height": height,
            "refresh_rate_hz": refresh,
            "target_refresh_hz": refresh,
            "fallback_refresh_hz": fallback,
        },
        "capture": {
            "preferred": capture,
        },
        "encode": {
            "preferred_encoder": encoder,
            "bitrate_kbps": clamp(bitrate_mbps * 1000, 100, 100_000),
        },
        "transport": {
            "signaling_port": port,
            "mdns_advertise": mdns,
        },
    }


def apply_niri_layout(
    side: str,
    align: str,
    scale: str,
    transform: str,
    preferred_primary: str = "",
    desired_width: int | None = None,
    desired_height: int | None = None,
    wait_seconds: float = 0.0,
) -> bool:
    side = side if side in VALID_SIDES else "left"
    align = align if align in VALID_ALIGNS else "center"
    transform = transform if transform in VALID_TRANSFORMS else "normal"

    deadline = time.monotonic() + max(0.0, wait_seconds)
    evdi_out: str | None = None
    primary_out: str | None = None
    outputs: dict | None = None

    while True:
        evdi_connectors = discover_evdi_connectors()
        outputs = get_niri_outputs()
        if outputs:
            evdi_out, primary_out = pick_outputs(outputs, evdi_connectors, preferred_primary)
            if evdi_out and evdi_out in outputs and primary_out and primary_out in outputs:
                if outputs[evdi_out].get("logical") and outputs[primary_out].get("logical"):
                    break
        if time.monotonic() >= deadline:
            break
        time.sleep(0.25)

    if not outputs or not evdi_out or evdi_out not in outputs or not primary_out or primary_out not in outputs:
        return False

    # Ensure EVDI output is turned on and using its preferred/matching mode
    evdi_info = outputs[evdi_out]
    modes = evdi_info.get("modes") or []
    current_idx = evdi_info.get("current_mode")
    target_mode = None
    if desired_width and desired_height:
        for idx, m in enumerate(modes):
            if m.get("width") == desired_width and m.get("height") == desired_height:
                target_mode = (idx, m)
                break
    if target_mode is None:
        for idx, m in enumerate(modes):
            if m.get("is_preferred"):
                target_mode = (idx, m)
                break
    if target_mode is not None and target_mode[0] != current_idx:
        m = target_mode[1]
        hz = m.get("refresh_rate", 60000) / 1000.0
        mode_spec = f"{m['width']}x{m['height']}@{hz:.3f}"
        rc, _, _ = run_cmd(["niri", "msg", "output", evdi_out, "mode", mode_spec], timeout=2.0)
        if rc != 0:
            run_cmd(["niri", "msg", "output", evdi_out, "mode", f"{m['width']}x{m['height']}"], timeout=2.0)

    # Apply scale and transform before querying logical geometry
    scale_clean = scale.strip()
    if scale_clean:
        if scale_clean == "auto":
            run_cmd(["niri", "msg", "output", evdi_out, "scale", "auto"], timeout=2.0)
        else:
            try:
                scale_val = max(0.5, min(4.0, float(scale_clean)))
                run_cmd(["niri", "msg", "output", evdi_out, "scale", f"{scale_val:g}"], timeout=2.0)
            except ValueError:
                pass

    run_cmd(["niri", "msg", "output", evdi_out, "transform", transform], timeout=2.0)

    # Re-query outputs so we get niri's exact rounded logical dimensions
    outputs = get_niri_outputs() or outputs
    p_out = outputs.get(primary_out) or {}
    v_out = outputs.get(evdi_out) or {}
    p_log = p_out.get("logical")
    v_log = v_out.get("logical")
    if not p_log or not v_log:
        return False

    def output_span(out_obj: dict, log_obj: dict) -> tuple[int, int]:
        lw = int(log_obj.get("width", 1920))
        lh = int(log_obj.get("height", 1080))
        modes_list = out_obj.get("modes") or []
        cur_idx = out_obj.get("current_mode")
        scale_val = float(log_obj.get("scale") or 1.0)
        tr = str(log_obj.get("transform") or "Normal")
        if isinstance(cur_idx, int) and 0 <= cur_idx < len(modes_list) and scale_val > 0:
            cm = modes_list[cur_idx]
            phys_w = int(cm.get("width", lw))
            phys_h = int(cm.get("height", lh))
            if "90" in tr or "270" in tr:
                phys_w, phys_h = phys_h, phys_w
            # Niri uses rounded physical/scale dimensions for overlap checks while
            # reporting floored integers in logical.width/height; take max to avoid
            # sub-pixel overlaps that push the primary output aside.
            lw = max(lw, round(phys_w / scale_val))
            lh = max(lh, round(phys_h / scale_val))
        return lw, lh

    px = int(p_log.get("x", 0))
    py = int(p_log.get("y", 0))
    pw, ph = output_span(p_out, p_log)
    vw, vh = output_span(v_out, v_log)

    def aligned(origin: int, primary_span: int, virtual_span: int) -> int:
        if align == "start":
            return origin
        if align == "end":
            return origin + primary_span - virtual_span
        return origin + round((primary_span - virtual_span) / 2)

    def compute_pos(pad: int = 0) -> tuple[int, int]:
        if side == "left":
            return px - vw - pad, aligned(py, ph, vh)
        if side == "right":
            return px + pw + pad, aligned(py, ph, vh)
        if side == "top":
            return aligned(px, pw, vw), py - vh - pad
        return aligned(px, pw, vw), py + ph + pad

    vx, vy = compute_pos(0)
    rc, _, _ = run_cmd(
        ["niri", "msg", "output", evdi_out, "position", "set", "--", str(vx), str(vy)],
        timeout=2.0,
    )
    if rc != 0:
        return False

    # Safety check: if niri still detected a 1px fractional overlap and displaced
    # the primary output, nudge outward by 1px and keep primary anchored.
    after = get_niri_outputs()
    if after and primary_out in after:
        after_p = (after[primary_out] or {}).get("logical") or {}
        if int(after_p.get("x", px)) != px or int(after_p.get("y", py)) != py:
            vx, vy = compute_pos(1)
            run_cmd(
                ["niri", "msg", "output", evdi_out, "position", "set", "--", str(vx), str(vy)],
                timeout=2.0,
            )
    return True


def ensure_service_installed() -> None:
    unit = pathlib.Path.home() / ".config" / "systemd" / "user" / SERVICE_NAME
    if unit.is_file():
        return
    binary = find_orbiscreen_bin()
    if binary:
        run_cmd([binary, "service", "install"], timeout=5.0)


def cmd_apply(force_restart: bool = False) -> int:
    desired = build_desired_config_from_env()
    toml_changed = write_config_if_changed(desired)

    desired_state = os.environ.get("ORBI_DESIRED_STATE", "preserve").strip().lower()
    if desired_state not in ("running", "stopped", "preserve"):
        desired_state = "preserve"

    side = os.environ.get("ORBI_ATTACH_SIDE", "left").strip().lower()
    align = os.environ.get("ORBI_ATTACH_ALIGN", "center").strip().lower()
    scale = os.environ.get("ORBI_SCALE", "1.2").strip()
    transform = os.environ.get("ORBI_TRANSFORM", "normal").strip().lower()
    primary = os.environ.get("ORBI_PRIMARY_OUTPUT", "").strip()

    systemd_state = get_systemd_state()
    currently_active = systemd_state == "active"

    if desired_state == "stopped":
        if currently_active:
            run_cmd(["systemctl", "--user", "stop", SERVICE_NAME], timeout=8.0)
        return 0

    if desired_state == "preserve" and not currently_active and not force_restart:
        return 0

    ensure_service_installed()
    restarted = False
    if not currently_active:
        run_cmd(["systemctl", "--user", "start", SERVICE_NAME], timeout=8.0)
        restarted = True
    elif toml_changed or force_restart:
        run_cmd(["systemctl", "--user", "restart", SERVICE_NAME], timeout=8.0)
        restarted = True

    apply_niri_layout(
        side=side,
        align=align,
        scale=scale,
        transform=transform,
        preferred_primary=primary,
        desired_width=int(desired["display"]["width"]),
        desired_height=int(desired["display"]["height"]),
        wait_seconds=6.0 if restarted else 0.5,
    )
    return 0


def cmd_layout() -> int:
    cfg = read_config_toml()
    side = os.environ.get("ORBI_ATTACH_SIDE", "left").strip().lower()
    align = os.environ.get("ORBI_ATTACH_ALIGN", "center").strip().lower()
    scale = os.environ.get("ORBI_SCALE", "1.2").strip()
    transform = os.environ.get("ORBI_TRANSFORM", "normal").strip().lower()
    primary = os.environ.get("ORBI_PRIMARY_OUTPUT", "").strip()

    apply_niri_layout(
        side=side,
        align=align,
        scale=scale,
        transform=transform,
        preferred_primary=primary,
        desired_width=int(cfg["display"]["width"]),
        desired_height=int(cfg["display"]["height"]),
        wait_seconds=1.5,
    )
    return 0


def main() -> int:
    action = sys.argv[1] if len(sys.argv) > 1 else ""
    if action == "status":
        return cmd_status()
    if action == "apply":
        return cmd_apply(force_restart=parse_bool(os.environ.get("ORBI_FORCE_RESTART"), False))
    if action == "restart":
        return cmd_apply(force_restart=True)
    if action == "layout":
        return cmd_layout()
    sys.stderr.write("usage: orbiscreen-helper.py {status|apply|restart|layout}\n")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
