"""AI Controller Pro for Linux (GNOME): listener service and configuration app."""

VERSION = "0.1.0"

# The macropad (see hardware/keymap.yaml): USB 1189:8890, ch57x-2 family.
PAD_VENDOR = 0x1189
PAD_PRODUCT = 0x8890

# D-Bus names. The listener owns DAEMON_*; the GNOME Shell extension owns SHELL_*.
DAEMON_BUS = "io.github.rocha134.AIControllerPro"
DAEMON_PATH = "/io/github/rocha134/AIControllerPro"
DAEMON_IFACE = "io.github.rocha134.AIControllerPro.Daemon"
SHELL_BUS = "io.github.rocha134.AIControllerPro.Shell"
SHELL_PATH = "/io/github/rocha134/AIControllerPro/Shell"
SHELL_IFACE = "io.github.rocha134.AIControllerPro.Shell"
