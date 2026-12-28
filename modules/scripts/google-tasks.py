"""Google Tasks for the Noctalia plugin (rice/noctalia/plugins/tasks).

  google-tasks list                         open tasks, as JSON
  google-tasks add <title> [YYYY-MM-DD]     new task in the default list
  google-tasks done|undo <list id> <task id>

Every command prints {"tasks": [...]} or {"error": "...", "login": true|false}.
The account comes from GNOME Online Accounts, which keeps the credentials in the
keyring: nothing secret is stored or printed here. Dated tasks are also written
as all-day events to ~/.local/share/google-tasks, a calendar Noctalia displays.
"""

import datetime
import hashlib
import json
import os
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://tasks.googleapis.com/tasks/v1"
CALENDAR = (
    Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    / "google-tasks"
)
GOA = "org.gnome.OnlineAccounts"


class Failure(Exception):
    def __init__(self, message, login=False):
        super().__init__(message)
        self.login = login


def bus(path, interface, method):
    result = subprocess.run(
        ["busctl", "--user", "--json=short", "call", GOA, path, interface, method],
        capture_output=True,
        text=True,
        check=False,
        timeout=40,
    )
    if result.returncode != 0:
        raise Failure(result.stderr.strip() or "Online Accounts does not answer")
    return json.loads(result.stdout)["data"]


def token():
    objects = bus(
        "/org/gnome/OnlineAccounts",
        "org.freedesktop.DBus.ObjectManager",
        "GetManagedObjects",
    )[0]
    for path, interfaces in objects.items():
        account = interfaces.get(f"{GOA}.Account", {})
        if account.get("ProviderType", {}).get("data") != "google":
            continue
        try:
            return bus(path, f"{GOA}.OAuth2Based", "GetAccessToken")[0]
        except Failure as error:
            raise Failure(
                "Google asks you to sign in again", login=True
            ) from error
    raise Failure("No Google account connected", login=True)


def call(auth, method, path, body=None, **query):
    url = f"{API}/{path}"
    if query:
        url += "?" + urllib.parse.urlencode(query)
    request = urllib.request.Request(
        url,
        method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={
            "Authorization": f"Bearer {auth}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(request, timeout=20) as answer:
        return json.loads(answer.read() or b"{}")


def pages(auth, path, **query):
    page = {}
    while True:
        answer = call(auth, "GET", path, **query, **page)
        yield from answer.get("items", [])
        if "nextPageToken" not in answer:
            return
        page = {"pageToken": answer["nextPageToken"]}


def fetch(auth):
    tasks = []
    lists = list(pages(auth, "users/@me/lists", maxResults=100))
    for entry in lists:
        where = urllib.parse.quote(entry["id"], safe="")
        for task in pages(
            auth, f"lists/{where}/tasks", maxResults=100, showCompleted="false"
        ):
            if not task.get("title", "").strip():
                continue
            tasks.append(
                {
                    "id": task["id"],
                    "list": entry["id"],
                    "listTitle": entry["title"] if len(lists) > 1 else "",
                    "title": task["title"].strip(),
                    "notes": task.get("notes", "").strip(),
                    # Google only keeps the day, the time is always midnight UTC.
                    "due": task.get("due", "")[:10],
                    "position": task.get("position", ""),
                }
            )
    tasks.sort(key=lambda t: (t["due"] or "9999", t["listTitle"], t["position"]))
    return tasks


def escape(text):
    for plain, escaped in (("\\", "\\\\"), (";", "\\;"), (",", "\\,"), ("\r", ""), ("\n", "\\n")):
        text = text.replace(plain, escaped)
    return text


def write_calendar(tasks):
    CALENDAR.mkdir(parents=True, exist_ok=True, mode=0o700)
    wanted = {"displayname": "Tasks\n"}
    for task in tasks:
        if not task["due"]:
            continue
        day = datetime.date.fromisoformat(task["due"])
        uid = hashlib.sha256(f"{task['list']}/{task['id']}".encode()).hexdigest()[:32]
        lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//google-tasks//EN",
            "BEGIN:VEVENT",
            f"UID:{uid}",
            f"DTSTAMP:{day:%Y%m%d}T000000Z",
            f"DTSTART;VALUE=DATE:{day:%Y%m%d}",
            f"DTEND;VALUE=DATE:{day + datetime.timedelta(days=1):%Y%m%d}",
            f"SUMMARY:☐ {escape(task['title'])}",
        ]
        if task["notes"]:
            lines.append(f"DESCRIPTION:{escape(task['notes'])}")
        lines += ["END:VEVENT", "END:VCALENDAR", ""]
        wanted[f"{uid}.ics"] = "\r\n".join(lines)

    for old in CALENDAR.glob("*.ics"):
        if old.name not in wanted:
            old.unlink()
    for name, content in wanted.items():
        path = CALENDAR / name
        if path.exists() and path.read_bytes() == content.encode():
            continue
        temporary = CALENDAR / f".{name}.tmp"
        temporary.write_bytes(content.encode())
        temporary.replace(path)


def run(arguments):
    command, *rest = arguments or ["list"]
    auth = token()
    if command == "add":
        body = {"title": rest[0]}
        if len(rest) > 1 and rest[1]:
            body["due"] = f"{datetime.date.fromisoformat(rest[1])}T00:00:00.000Z"
        call(auth, "POST", "lists/@default/tasks", body)
    elif command in ("done", "undo"):
        where, task = (urllib.parse.quote(value, safe="") for value in rest)
        status = "completed" if command == "done" else "needsAction"
        call(auth, "PATCH", f"lists/{where}/tasks/{task}", {"status": status})
    elif command != "list":
        raise Failure(f"unknown command: {command}")
    tasks = fetch(auth)
    write_calendar(tasks)
    return {"tasks": tasks}


def main():
    try:
        answer = run(sys.argv[1:])
    except Failure as error:
        answer = {"error": str(error), "login": error.login}
    except urllib.error.HTTPError as error:
        answer = {
            "error": f"Google answered with error {error.code}",
            "login": error.code == 401,
        }
    except (OSError, subprocess.TimeoutExpired):
        answer = {"error": "Google cannot be reached", "login": False}
    print(json.dumps(answer))


if __name__ == "__main__":
    main()
