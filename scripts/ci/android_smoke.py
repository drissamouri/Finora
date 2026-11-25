"""Exercise the installed release APK on the disposable CI emulator."""
import re
import subprocess
import time
from xml.etree import ElementTree

PACKAGE = "com.glassledger.app"
ACTIVITY = f"{PACKAGE}/.MainActivity"


def adb(*arguments):
    return subprocess.check_output(["adb", *arguments], text=True, timeout=35).strip()


def screen():
    adb("shell", "uiautomator", "dump", "/sdcard/glassledger-smoke.xml")
    data = adb("exec-out", "cat", "/sdcard/glassledger-smoke.xml")
    return ElementTree.fromstring(data).iter("node")


def wait_for(label, seconds=55):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        for node in screen():
            values = (node.get(key, "") for key in ("text", "content-desc", "hint"))
            if any(label.casefold() in value.casefold() for value in values):
                return node
        time.sleep(0.5)
    raise RuntimeError(f"The installed app did not show {label!r}.")


def tap(label):
    node = wait_for(label)
    left, top, right, bottom = map(int, re.findall(r"\d+", node.attrib["bounds"]))
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


def launch():
    result = adb("shell", "am", "start", "-W", "-n", ACTIVITY)
    if "Status: ok" not in result or not adb("shell", "pidof", PACKAGE):
        raise RuntimeError(f"The signed APK did not start: {result}")


def enter(label, value):
    tap(label)
    adb("shell", "input", "text", value)
    adb("shell", "input", "keyevent", "KEYCODE_BACK")


if __name__ == "__main__":
    launch()
    wait_for("Welcome to GlassLedger")
    enter("First account", "Checking")
    enter("Opening balance", "5000")
    tap("Open my ledger")
    wait_for("5,000.00 MAD")
    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    wait_for("5,000.00 MAD")
    print("The signed installation retained its account balance after force-stop and relaunch.")
