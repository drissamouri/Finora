"""Exercise the installed release APK on the disposable CI emulator."""
import argparse
import re
import subprocess
import time
from xml.etree import ElementTree

PACKAGE = "com.glassledger.app"
ACTIVITY = f"{PACKAGE}/com.drissamouri.finora.MainActivity"


def adb(*arguments):
    return subprocess.check_output(["adb", *arguments], text=True, timeout=35).strip()


def screen():
    path = "/sdcard/finora-smoke.xml"
    result = adb("shell", "uiautomator", "dump", path)
    if path not in result:
        return []
    data = adb("exec-out", "cat", path)
    return list(ElementTree.fromstring(data).iter("node"))


def wait_for(label, field_index=None, seconds=55):
    deadline = time.monotonic() + seconds
    last = []
    while time.monotonic() < deadline:
        last = screen()
        candidates = last
        if field_index is not None:
            candidates = [
                node for node in last if node.get("class") == "android.widget.EditText"
            ]
        for node in candidates:
            values = (node.get(key, "") for key in ("text", "content-desc", "hint"))
            if any(label.casefold() in value.casefold() for value in values):
                return node
        # Flutter can expose an editable node without its Material decoration.
        if field_index is not None and len(candidates) > field_index:
            return candidates[field_index]
        time.sleep(0.5)
    visible = [
        (node.get("package"), node.get("class"), node.get("text"), node.get("content-desc"))
        for node in last[:60]
    ]
    raise RuntimeError(f"The installed app did not show {label!r}. Visible nodes: {visible}")


def tap(label, field_index=None):
    node = wait_for(label, field_index)
    left, top, right, bottom = map(int, re.findall(r"\d+", node.attrib["bounds"]))
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


def launch():
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    adb("shell", "wm", "dismiss-keyguard")
    result = adb("shell", "am", "start", "-W", "-n", ACTIVITY)
    if "Status: ok" not in result or not adb("shell", "pidof", PACKAGE):
        raise RuntimeError(f"The signed APK did not start: {result}")


def enter(label, value, field_index):
    tap(label, field_index)
    adb("shell", "input", "text", value)
    adb("shell", "input", "keyevent", "KEYCODE_BACK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-keyboard", action="store_true")
    args = parser.parse_args()
    adb("shell", "svc", "power", "stayon", "true")
    adb("shell", "settings", "put", "global", "device_provisioned", "1")
    adb("shell", "settings", "put", "secure", "user_setup_complete", "1")
    adb("shell", "settings", "put", "secure", "show_ime_with_hard_keyboard", "1")
    launch()
    wait_for("Welcome to Finora")
    if not args.no_keyboard:
        enter("First account", "Checking", 0)
        enter("Opening balance", "5000", 1)
    tap("Open Finora")
    expected = "Left this month" if args.no_keyboard else "5,000.00 MAD"
    wait_for(expected)
    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    wait_for(expected)
    if args.no_keyboard:
        tap("Transfers")
        wait_for("Add transfer")
        print("The installed app reopened after setup and opened Transfers.")
    else:
        print("The signed installation retained its account balance after force-stop and relaunch.")
