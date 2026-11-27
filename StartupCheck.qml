import QtQuick
import qs.Common

QtObject {
    function check(done) {
        Proc.runCommand("orbiscreen.depsCheck", [
            "sh", "-c",
            "command -v python3 >/dev/null 2>&1 || exit 11; " +
            "(command -v orbiscreen >/dev/null 2>&1 || [ -x \"$HOME/.local/bin/orbiscreen\" ]) || exit 12; " +
            "exit 0"
        ], (stdout, exitCode) => {
            if (exitCode === 11) {
                done({
                    title: I18n.tr("python3 is required"),
                    details: I18n.tr("Install python3 with your package manager; it manages orbiscreen.toml and niri output layout.")
                })
                return
            }
            if (exitCode === 12) {
                done({
                    title: I18n.tr("orbiscreen binary not found"),
                    details: I18n.tr("Install orbiscreen on PATH or at ~/.local/bin/orbiscreen to manage virtual displays.")
                })
                return
            }
            done(null)
        })
    }
}
