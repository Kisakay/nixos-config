"""Reopens the apps of the last niri session where they were, like macOS.

Runs for the whole session (niri-session.service): restores once after login,
then records the open windows. Restored: apps, screen, workspace, column order,
stacked windows, width, floating position, folder of each terminal. What is
inside a window (tabs, files, chats) is up to each app.

Screens can be slow to wake up, or drop out for a moment: windows are placed once
the screens are there and stable, a late screen gets its windows when it shows
up, and nothing is recorded while a screen is missing.
"""

import hashlib
import json
import os
import re
import shlex
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

POLL = 5  # seconds between two looks at the windows
RESTORE_TIMEOUT = 60  # slow apps (Discord, Steam) get this long to show up
AUTOSTART_DELAY = 3  # let session-autostart.nix start its apps first
QUIET = 3  # no new window for this long: put the columns in order
SCREEN_STABLE = 2  # a screen counts once it has stayed there this long
SCREEN_TIMEOUT = 20  # login does not wait longer than this for a screen
SCREEN_LATE = 300  # a screen this late still gets its windows
SCREEN_GONE = 600  # past this, a missing screen is considered unplugged

# Every window is its own process: launched once per window. Any other app is
# launched once and reopens its own windows.
PER_WINDOW = {"com.system76.CosmicTerm", "com.system76.CosmicFiles"}
TERMINALS = {"com.system76.CosmicTerm"}

# Started at login by session-autostart.nix (maybe hidden in the tray) and happy
# to run twice: the hidden copy is stopped before opening the window.
AUTOSTARTED = {"cleanroom": "autostart-cleanroom.service"}

# Useless without the file they were showing, or not worth reopening.
SKIP = re.compile(
    r"^(mpv|vlc|org\.gnome\.Loupe|com\.system76\.Cosmic(Player|Viewer|Reader)"
    r"|dev\.noctalia\..*|steam_app_.*|gamescope|Tor Browser|gsr-ui"
    r"|xdg-desktop-portal.*|gcr-prompter|org\.gnome\.seahorse.*)$",
    re.IGNORECASE,
)

STATE = Path(
    os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state"
) / "niri-session/session.json"


def log(message):
    print(message, flush=True)


# ── niri ────────────────────────────────────────────────────────────────


def request(payload):
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(5)
        sock.connect(os.environ["NIRI_SOCKET"])
        sock.sendall(json.dumps(payload).encode() + b"\n")
        with sock.makefile() as reply:
            answer = json.loads(reply.readline())
    if "Err" in answer:
        raise RuntimeError(answer["Err"])
    return answer["Ok"]


def action(name, **args):
    try:
        request({"Action": {name: args}})
    except RuntimeError as error:
        log(f"{name} {args}: {error}")


def get_windows():
    return request("Windows")["Windows"]


def get_workspaces():
    return {w["id"]: w for w in request("Workspaces")["Workspaces"]}


def get_outputs():
    """Screens in use, by connector name."""
    outputs = request("Outputs")["Outputs"]
    return {name: o for name, o in outputs.items() if o.get("logical")}


def screen_id(output):
    # The connector name can change from one boot to the next, this does not.
    return " ".join(str(output.get(k) or "") for k in ("make", "model", "serial"))


def find_output(entry, outputs):
    """Connector of the screen a window was on, None if it is not there."""
    same = [n for n, o in outputs.items() if screen_id(o) == entry.get("screen")]
    if len(same) == 1:
        return same[0]
    return entry["output"] if entry["output"] in outputs else None


def wait_for_screens(entries):
    """Waits for the screens of these windows, then for all to be stable."""
    start = changed = time.monotonic()
    before = None
    while time.monotonic() - start < SCREEN_TIMEOUT:
        outputs = get_outputs()
        now = {name: o["logical"] for name, o in outputs.items()}
        if now != before:
            before, changed = now, time.monotonic()
        ready = all(find_output(e, outputs) for e in entries)
        if ready and time.monotonic() - changed >= SCREEN_STABLE:
            return
        time.sleep(min(0.25, SCREEN_STABLE))
    log("a screen is still missing, going on without it")


# ── Saving ──────────────────────────────────────────────────────────────


def title_hash(window):
    # Only used to tell windows of one app apart: no readable title on disk.
    return hashlib.sha256((window["title"] or "").encode()).hexdigest()[:16]


def terminal_folder(pid):
    try:
        children = Path(f"/proc/{pid}/task/{pid}/children").read_text().split()
        for child in children:
            folder = os.readlink(f"/proc/{child}/cwd")
            if os.path.isdir(folder):
                return folder
    except OSError:
        pass
    return None


def snapshot():
    workspaces = get_workspaces()
    outputs = get_outputs()
    saved = []
    for window in get_windows():
        app = window["app_id"]
        workspace = workspaces.get(window["workspace_id"])
        if not app or SKIP.match(app) or not workspace or not workspace["output"]:
            continue
        layout = window["layout"]
        output = outputs.get(workspace["output"])
        if not output:
            continue
        entry = {
            "app": app,
            "title": title_hash(window),
            "output": workspace["output"],
            "screen": screen_id(output),
            "workspace": workspace["idx"],
            "position": layout["pos_in_scrolling_layout"],
            "size": layout["window_size"],
            "edges": layout["window_size"][0] >= output["logical"]["width"],
            "floating": window["is_floating"],
            "floating_at": layout["tile_pos_in_workspace_view"],
            "focused": window["is_focused"],
        }
        if app in TERMINALS:
            entry["folder"] = terminal_folder(window["pid"])
        saved.append(entry)
    saved.sort(
        key=lambda e: (e["output"], e["workspace"], e["position"] or [999, 0])
    )
    return saved


def write(saved):
    STATE.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    temporary = STATE.with_suffix(".tmp")
    with open(os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(saved, f, indent=1)
    temporary.replace(STATE)


def watch(late):
    # Two identical looks in a row before writing: when the session closes, the
    # apps vanish one by one and must not be recorded as closed.
    previous = written = missing_since = None
    late_until = time.monotonic() + SCREEN_LATE
    screens = {entry["screen"] for entry in late.values() if "screen" in entry}
    while True:
        time.sleep(POLL)
        try:
            outputs = get_outputs()
            if late and any(find_output(e, outputs) for e in late.values()):
                late = place_late(late)
                previous = None
                continue
            if time.monotonic() > late_until:
                late = {}

            # Without one of its screens, niri moves the windows to the others:
            # keep the last good session until the screen is back.
            now = {screen_id(o) for o in outputs.values()}
            if screens - now:
                missing_since = missing_since or time.monotonic()
                if time.monotonic() - missing_since < SCREEN_GONE:
                    previous = None
                    continue
            missing_since, screens = None, now
            current = snapshot()
        except (OSError, RuntimeError, ValueError) as error:
            log(f"niri does not answer: {error}")
            previous = None
            continue
        if current == previous and current != written:
            write(current)
            written = current
        previous = current


# ── Restoring ───────────────────────────────────────────────────────────


def desktop_commands():
    """Launch command of each installed app, by desktop id and window class."""
    commands = {}
    home = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    folders = [home, *os.environ.get("XDG_DATA_DIRS", "").split(":")]
    folders.append("/run/current-system/sw/share")
    for folder in filter(None, folders):
        for path in sorted(Path(folder, "applications").glob("**/*.desktop")):
            try:
                text = path.read_text(errors="replace")
            except OSError:
                continue
            entry = text.partition("[Desktop Entry]")[2].partition("\n[")[0]
            keys = dict(re.findall(r"^(\w+)\s*=\s*(.*?)\s*$", entry, re.MULTILINE))
            if "Exec" not in keys or keys.get("Hidden") == "true":
                continue
            try:
                words = shlex.split(keys["Exec"])
            except ValueError:
                continue
            command = [w for w in words if not re.fullmatch(r"%[a-zA-Z]", w)]
            commands.setdefault(path.stem.lower(), command)
            if keys.get("StartupWMClass"):
                commands.setdefault("class:" + keys["StartupWMClass"].lower(), command)
    return commands


def launch(saved):
    commands = desktop_commands()
    expected, launched = [], set()
    for entry in saved:
        app = entry["app"]
        if app in launched and app not in PER_WINDOW:
            expected.append(entry)
            continue
        command = commands.get(app.lower()) or commands.get("class:" + app.lower())
        if not command:
            log(f"no launcher for {app}, skipped")
            continue
        folder = entry.get("folder")
        if folder and os.path.isdir(folder):
            command = [*command, "--working-directory", folder]
        if app in AUTOSTARTED:
            subprocess.run(
                ["systemctl", "--user", "stop", AUTOSTARTED[app]],
                check=False,
                timeout=20,
            )
        log(f"launching {app}")
        action("Spawn", command=command)
        launched.add(app)
        expected.append(entry)
        time.sleep(0.2)
    return expected


def match(window, waiting):
    """The saved entry a new window stands for."""
    same_app = [e for e in waiting if e["app"] == window["app_id"]]
    if window["app_id"] in TERMINALS:
        folder = terminal_folder(window["pid"])
        same_app.sort(key=lambda e: e.get("folder") != folder)
    else:
        title = title_hash(window)
        same_app.sort(key=lambda e: e["title"] != title)
    return same_app[0] if same_app else None


def shape(window, entry):
    number = window["id"]
    width, height = entry["size"]
    if entry["floating"]:
        action("MoveWindowToFloating", id=number)
        action("SetWindowWidth", id=number, change={"SetFixed": width})
        action("SetWindowHeight", id=number, change={"SetFixed": height})
    else:
        if window["is_floating"]:
            action("MoveWindowToTiling", id=number)
        if entry["edges"]:
            action("MaximizeWindowToEdges", id=number)
        else:
            action("SetWindowWidth", id=number, change={"SetFixed": width})


def place(placed):
    """Sends each window to its screen and workspace.

    Workspaces only exist once they have windows, so they are filled from the
    top, and one whose apps are not there yet leaves no gap.
    """
    connected = get_outputs()
    windows = {w["id"]: w for w in get_windows()}
    groups = {}
    for number, entry in placed.items():
        output = find_output(entry, connected)
        if number in windows and output:
            groups.setdefault((output, entry["workspace"]), []).append(number)
    rank = {}
    for output, workspace in sorted(groups):
        rank[output] = rank.get(output, 0) + 1
        for number in groups[output, workspace]:
            now = {w["id"]: w for w in get_windows()}.get(number)
            where = get_workspaces().get(now["workspace_id"]) if now else None
            if not where:
                continue
            if where["output"] != output:
                action("MoveWindowToMonitor", id=number, output=output)
            elif where["idx"] == rank[output]:
                continue
            action(
                "MoveWindowToWorkspace",
                window_id=number,
                reference={"Index": rank[output]},
                focus=False,
            )


def arrange(placed):
    """Column order, stacks and floating positions, once everything is there."""
    groups = {}
    for number, entry in placed.items():
        if entry["floating"]:
            if entry["floating_at"]:
                x, y = entry["floating_at"]
                action(
                    "MoveFloatingWindow",
                    id=number,
                    x={"SetFixed": x},
                    y={"SetFixed": y},
                )
        elif entry["position"]:
            column, tile = entry["position"]
            key = (entry["output"], entry["workspace"])
            groups.setdefault(key, {}).setdefault(column, []).append((tile, number))

    for columns in groups.values():
        for index, column in enumerate(sorted(columns), start=1):
            stack = [number for _, number in sorted(columns[column])]
            for offset, number in enumerate(stack):
                action("FocusWindow", id=number)
                action("MoveColumnToIndex", index=index + min(offset, 1))
                if offset:
                    action("FocusWindow", id=stack[0])
                    action("ConsumeWindowIntoColumn")
            if len(stack) > 1:
                for number in stack:
                    height = placed[number]["size"][1]
                    action("SetWindowHeight", id=number, change={"SetFixed": height})
        first = columns[min(columns)]
        action("FocusWindow", id=min(first)[1])

    for number, entry in placed.items():
        if entry["focused"]:
            action("FocusWindow", id=number)


def present(placed):
    """The windows still open whose screen is there."""
    outputs = get_outputs()
    alive = {w["id"] for w in get_windows()}
    return {n: e for n, e in placed.items() if n in alive and find_output(e, outputs)}


def place_late(late):
    """Moves the windows of a screen that has just shown up."""
    log("a missing screen is back, placing its windows")
    wait_for_screens([])
    here = present(late)
    place(here)
    alive = {w["id"]: w for w in get_windows()}
    for number, entry in here.items():
        shape(alive[number], entry)
    arrange(here)
    return {n: e for n, e in late.items() if n in alive and n not in here}


def restore():
    """Returns the windows whose screen is not there yet."""
    try:
        saved = json.loads(STATE.read_text())
    except FileNotFoundError:
        return {}
    except ValueError as error:
        log(f"unreadable session, ignored: {error}")
        return {}
    if not saved:
        return {}

    # Keeps the last session at hand if this one goes wrong.
    STATE.with_name("previous.json").write_text(json.dumps(saved, indent=1))
    STATE.with_name("previous.json").chmod(0o600)

    known = {w["id"] for w in get_windows() if w["app_id"] not in {e["app"] for e in saved}}
    time.sleep(AUTOSTART_DELAY)
    wait_for_screens(saved)
    waiting = launch(saved)
    placed, screens = {}, set(get_outputs())
    changed = None  # time of the last change not put in order yet
    deadline = time.monotonic() + RESTORE_TIMEOUT
    while waiting and time.monotonic() < deadline:
        time.sleep(0.4)
        now = set(get_outputs())
        fresh, screens = now != screens, now
        for window in get_windows():
            if window["id"] in known or not window["app_id"]:
                continue
            entry = match(window, waiting)
            known.add(window["id"])
            if entry:
                waiting.remove(entry)
                placed[window["id"]] = entry
                shape(window, entry)
                fresh = True
        if fresh:
            place(placed)
            changed = time.monotonic()
        elif changed and time.monotonic() - changed > QUIET:
            place(placed)
            arrange(present(placed))
            changed = None
    wait_for_screens(placed.values())
    here = present(placed)
    if changed or set(get_outputs()) != screens:
        place(here)
        arrange(here)
    alive = {w["id"] for w in get_windows()}
    placed = {n: e for n, e in placed.items() if n in alive}
    late = {n: e for n, e in placed.items() if n not in here}
    log(
        f"restored {len(here)} windows, {len(late)} waiting for their screen, "
        f"{len(waiting)} missing"
    )
    return late


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    # Once per niri session: restarting the service must not reopen anything.
    marker = Path(os.environ["XDG_RUNTIME_DIR"], "niri-session.restored")
    session = os.environ["NIRI_SOCKET"]
    late = {}
    if not marker.exists() or marker.read_text() != session:
        marker.write_text(session)
        try:
            late = restore()
        except Exception as error:  # still record the session afterwards
            log(f"restore stopped: {error!r}")
    watch(late)


if __name__ == "__main__":
    main()
