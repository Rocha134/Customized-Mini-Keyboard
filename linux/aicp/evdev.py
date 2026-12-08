"""Minimal evdev access for the macropad (no third-party modules).

The pad shows up as several input devices (two keyboards and a mouse). The
listener opens all of them and grabs them (EVIOCGRAB): while grabbed, their keys
reach only this program, never the desktop. That matters on GNOME, where F13
opens Settings and F20 toggles the microphone, and it also means F13-F20 from any
other keyboard are left alone.
"""
import errno
import fcntl
import os
import struct

from . import keycodes

EVIOCGRAB = 0x40044590
EV_KEY, EV_REL = 0x01, 0x02
REL_HWHEEL, REL_WHEEL = 0x06, 0x08
EVENT = struct.Struct("llHHi")  # struct input_event: timeval, type, code, value


def find_devices(vendor, product, sysfs="/sys/class/input", devdir="/dev/input"):
    """Returns [(device_path, name)] for every event node of the given USB device."""
    found = []
    try:
        entries = sorted(os.listdir(sysfs))
    except OSError:
        return found
    for entry in entries:
        if not entry.startswith("event"):
            continue
        base = os.path.join(sysfs, entry, "device")
        try:
            vid = int(_read(os.path.join(base, "id", "vendor")), 16)
            pid = int(_read(os.path.join(base, "id", "product")), 16)
        except (OSError, ValueError):
            continue
        if (vid, pid) == (vendor, product):
            try:
                name = _read(os.path.join(base, "name"))
            except OSError:
                name = entry
            found.append((os.path.join(devdir, entry), name))
    return found


def _read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read().strip()


def open_device(path, grab=True):
    """Opens an event node non-blocking. Returns (fd, grabbed). Raises OSError."""
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    grabbed = False
    if grab:
        try:
            fcntl.ioctl(fd, EVIOCGRAB, 1)
            grabbed = True
        except OSError as e:
            if e.errno != errno.EBUSY:
                os.close(fd)
                raise
    return fd, grabbed


def read_events(fd):
    """Reads what is pending. Returns [(time, type, code, value)], time in seconds as
    stamped by the kernel; raises OSError on unplug."""
    out = []
    while True:
        try:
            data = os.read(fd, EVENT.size * 64)
        except BlockingIOError:
            return out
        if not data:
            raise OSError(errno.ENODEV, "device closed")
        for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
            sec, usec, etype, code, value = EVENT.unpack_from(data, i)
            out.append((sec + usec / 1e6, etype, code, value))


def decode(etype, code, value):
    """Turns one raw event into the control codes it means, e.g. ['KEY_F13'].

    Only key presses count (not releases or auto-repeat). A mouse-wheel step
    (how some factory keymaps report the knob) becomes WHEEL_UP / WHEEL_DOWN,
    once per detent.
    """
    if etype == EV_KEY and value == 1:
        return [keycodes.CODES.get(code, f"KEY_{code}")]
    if etype == EV_REL and code in (REL_WHEEL, REL_HWHEEL) and value:
        return ["WHEEL_UP" if value > 0 else "WHEEL_DOWN"] * min(abs(value), 10)
    return []
