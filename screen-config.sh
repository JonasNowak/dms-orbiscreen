#!/usr/bin/env bash
# dms-orbiscreen backend.
#
#   screen-config.sh status   -> one JSON line describing daemon, EVDI, config & niri outputs
#   screen-config.sh apply    -> write orbiscreen.toml, manage service, apply niri layout from ORBI_* env vars
#   screen-config.sh layout   -> apply niri output position/scale/transform only (no daemon restart)
#   screen-config.sh restart  -> force restart orbiscreen.service and re-apply niri layout
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${XDG_RUNTIME_DIR:-/tmp}/dms-orbiscreen-apply.log"

log_action() {
    printf '%s %s state=%s res=%sx%s@%s(fb=%s) br=%sM enc=%s cap=%s side=%s(%s) scale=%s rot=%s\n' \
        "$(date +%T)" "$1" \
        "${ORBI_DESIRED_STATE:-preserve}" \
        "${ORBI_WIDTH:-1680}" "${ORBI_HEIGHT:-1188}" \
        "${ORBI_REFRESH_HZ:-90}" "${ORBI_FALLBACK_HZ:-60}" \
        "${ORBI_BITRATE_MBPS:-50}" "${ORBI_ENCODER:-x264}" \
        "${ORBI_CAPTURE:-auto}" \
        "${ORBI_ATTACH_SIDE:-left}" "${ORBI_ATTACH_ALIGN:-center}" \
        "${ORBI_SCALE:-1.2}" "${ORBI_TRANSFORM:-normal}" \
        >> "$LOG_FILE" 2>/dev/null || true
}

case "${1:-}" in
    status)
        exec python3 "$SCRIPT_DIR/orbiscreen-helper.py" status
        ;;
    apply)
        log_action "apply"
        exec python3 "$SCRIPT_DIR/orbiscreen-helper.py" apply
        ;;
    layout)
        log_action "layout"
        exec python3 "$SCRIPT_DIR/orbiscreen-helper.py" layout
        ;;
    restart)
        log_action "restart"
        exec python3 "$SCRIPT_DIR/orbiscreen-helper.py" restart
        ;;
    *)
        echo "usage: $0 {status|apply|layout|restart}" >&2
        exit 2
        ;;
esac
