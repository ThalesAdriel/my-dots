pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Native system file/folder picker via XDG Desktop Portal (org.freedesktop.portal.FileChooser -> Luciole / active portal),
// with graceful fallback to zenity / kdialog and an onUnavailable callback for inline fallback.
Singleton {
    id: root

    readonly property bool busy: pickerProcess.running

    property var _onChosen: null
    property var _onUnavailable: null

    readonly property string pythonHelper: `import json
import os
import random
import shutil
import subprocess
import sys
from urllib.parse import unquote, urlparse

def expand_start(raw):
    if not raw:
        return ""
    p = os.path.expanduser(str(raw).strip())
    if os.path.isdir(p):
        return p
    parent = os.path.dirname(p)
    if parent and os.path.isdir(parent):
        return parent
    return ""

def run_portal(opts):
    import gi
    gi.require_version("Gio", "2.0")
    gi.require_version("GLib", "2.0")
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    sender = bus.get_unique_name().lstrip(":").replace(".", "_")
    token = "qsbar_pick_%d_%d" % (os.getpid(), random.randint(1000, 999999))
    req_path = "/org/freedesktop/portal/desktop/request/%s/%s" % (sender, token)

    loop = GLib.MainLoop()
    result = {"status": "CANCELLED", "path": ""}

    def on_response(_conn, _sender, _path, _iface, _signal, params):
        code, results = params.unpack()
        if code == 0:
            uris = results.get("uris") or []
            if uris:
                uri = str(uris[0])
                if uri.startswith("file://"):
                    decoded = unquote(urlparse(uri).path)
                else:
                    decoded = uri
                result["status"] = "PATH"
                result["path"] = decoded
        loop.quit()

    sub_id = bus.signal_subscribe(
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Request",
        "Response",
        req_path,
        None,
        Gio.DBusSignalFlags.NO_MATCH_RULE,
        on_response,
    )

    portal_opts = {
        "handle_token": GLib.Variant("s", token),
        "modal": GLib.Variant("b", True),
    }

    folders = bool(opts.get("folders", False))
    if folders:
        portal_opts["directory"] = GLib.Variant("b", True)

    start_dir = expand_start(opts.get("start", ""))
    if start_dir:
        portal_opts["current_folder"] = GLib.Variant("ay", (start_dir + "\\0").encode("utf-8"))

    raw_filters = opts.get("nameFilters") or []
    patterns = [str(f).strip() for f in raw_filters if str(f).strip()]
    if (not folders) and patterns:
        filter_entries = [
            ("Matching files (%s)" % ", ".join(patterns), [(0, pat) for pat in patterns]),
            ("All files", [(0, "*")]),
        ]
        portal_opts["filters"] = GLib.Variant("a(sa(us))", filter_entries)

    title = str(opts.get("title") or ("Choose folder" if folders else "Choose file"))

    try:
        bus.call_sync(
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser",
            "OpenFile",
            GLib.Variant("(ssa{sv})", ("", title, portal_opts)),
            None,
            Gio.DBusCallFlags.NONE,
            -1,
            None,
        )
        loop.run()
    finally:
        bus.signal_unsubscribe(sub_id)

    return result["status"], result["path"]

def run_zenity(opts):
    exe = shutil.which("zenity")
    if not exe:
        return None
    folders = bool(opts.get("folders", False))
    title = str(opts.get("title") or ("Choose folder" if folders else "Choose file"))
    cmd = [exe, "--file-selection", "--title=" + title]
    if folders:
        cmd.append("--directory")
    start_dir = expand_start(opts.get("start", ""))
    if start_dir:
        cmd.append("--filename=" + start_dir.rstrip("/") + "/")
    raw_filters = opts.get("nameFilters") or []
    patterns = [str(f).strip() for f in raw_filters if str(f).strip()]
    if (not folders) and patterns:
        cmd.append("--file-filter=Matching files | " + " ".join(patterns))
        cmd.append("--file-filter=All files | *")
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    if proc.returncode == 0 and proc.stdout.strip():
        return ("PATH", proc.stdout.strip())
    return ("CANCELLED", "")

def run_kdialog(opts):
    exe = shutil.which("kdialog")
    if not exe:
        return None
    folders = bool(opts.get("folders", False))
    title = str(opts.get("title") or ("Choose folder" if folders else "Choose file"))
    start_dir = expand_start(opts.get("start", "")) or os.path.expanduser("~")
    if folders:
        cmd = [exe, "--title", title, "--getexistingdirectory", start_dir]
    else:
        raw_filters = opts.get("nameFilters") or []
        patterns = [str(f).strip() for f in raw_filters if str(f).strip()]
        filt = " ".join(patterns) if patterns else "*"
        cmd = [exe, "--title", title, "--getopenfilename", start_dir, filt]
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    if proc.returncode == 0 and proc.stdout.strip():
        return ("PATH", proc.stdout.strip())
    return ("CANCELLED", "")

def main():
    try:
        opts = json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}
    except Exception:
        opts = {}

    try:
        status, path = run_portal(opts)
        if status == "PATH" and path:
            print("PATH\\t" + path)
        else:
            print("CANCELLED")
        return 0
    except Exception:
        pass

    for fallback in (run_zenity, run_kdialog):
        res = fallback(opts)
        if res is not None:
            status, path = res
            if status == "PATH" and path:
                print("PATH\\t" + path)
            else:
                print("CANCELLED")
            return 0

    print("UNAVAILABLE")
    return 127

if __name__ == "__main__":
    sys.exit(main())
`

    // Pick a file or folder using the native system portal (Luciole / XDG Desktop Portal).
    // options: { folders?: bool, title?: string, start?: string, nameFilters?: string[] }
    // callback(path: string): called with the chosen local path if user confirmed.
    // onUnavailable(): optional fallback handler if no portal/zenity/kdialog is available.
    function pick(options: var, callback: var, onUnavailable: var): void {
        if (pickerProcess.running)
            return;

        const opts = options || {};
        const payload = JSON.stringify({
            folders: Boolean(opts.folders),
            title: opts.title ? String(opts.title) : "",
            start: opts.start ? String(opts.start) : "",
            nameFilters: Array.isArray(opts.nameFilters) ? opts.nameFilters : []
        });

        root._onChosen = typeof callback === "function" ? callback : null;
        root._onUnavailable = typeof onUnavailable === "function" ? onUnavailable : null;
        UiState.filePickerOpen = true;

        pickerProcess.command = ["python3", "-c", root.pythonHelper, payload];
        pickerProcess.running = true;
    }

    Component.onDestruction: {
        UiState.filePickerOpen = false;
    }

    Process {
        id: pickerProcess

        property string rawOutput: ""

        stdout: StdioCollector {
            onStreamFinished: pickerProcess.rawOutput = this.text
        }

        onExited: exitCode => {
            UiState.filePickerOpen = false;
            const out = String(pickerProcess.rawOutput || "").trim();
            pickerProcess.rawOutput = "";

            const onChosen = root._onChosen;
            const onUnavailable = root._onUnavailable;
            root._onChosen = null;
            root._onUnavailable = null;

            if (out.startsWith("PATH\t")) {
                const chosen = out.slice(5).trim();
                if (chosen !== "" && onChosen)
                    onChosen(chosen);
                return;
            }

            if (exitCode === 127 || out === "UNAVAILABLE") {
                if (onUnavailable)
                    onUnavailable();
            }
        }
    }
}
