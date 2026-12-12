#!/usr/bin/env python3
"""
logind PrepareForShutdown delay inhibitor daemon.
Holds a lightweight 'delay' lock on shutdown/reboot so session-manager.py can
snapshot Hyprland + Kitty + Vim before systemd tears down the graphical session.
"""

from __future__ import annotations

import os
import signal
import subprocess
import sys
from pathlib import Path

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

SESSION_MGR = Path.home() / ".config/personal_scripts/session-manager.py"


class ShutdownGuard:
    def __init__(self) -> None:
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        self.bus = dbus.SystemBus()
        self.manager = dbus.Interface(
            self.bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1"),
            "org.freedesktop.login1.Manager",
        )
        self.lock_fd: int | None = None
        self.loop = GLib.MainLoop()

        self.bus.add_signal_receiver(
            self._on_prepare_for_shutdown,
            signal_name="PrepareForShutdown",
            dbus_interface="org.freedesktop.login1.Manager",
        )
        self._acquire_lock()

    def _acquire_lock(self) -> None:
        if self.lock_fd is not None:
            return
        try:
            fd_obj = self.manager.Inhibit(
                "shutdown",
                "Session Manager",
                "Snapshot workspaces, Kitty, and Vim before shutdown",
                "delay",
            )
            self.lock_fd = fd_obj.take()
        except Exception as e:
            print(f"[session-shutdown-guard] failed to acquire inhibit lock: {e}", file=sys.stderr)

    def _release_lock(self) -> None:
        if self.lock_fd is not None:
            try:
                os.close(self.lock_fd)
            except OSError:
                pass
            self.lock_fd = None

    def _on_prepare_for_shutdown(self, active: bool) -> None:
        if active:
            try:
                subprocess.run(
                    [sys.executable, str(SESSION_MGR), "save", "--kind", "shutdown"],
                    timeout=4.0,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except Exception as e:
                print(f"[session-shutdown-guard] save error: {e}", file=sys.stderr)
            finally:
                self._release_lock()
        else:
            self._acquire_lock()

    def stop(self, *_args: object) -> None:
        self._release_lock()
        if self.loop.is_running():
            self.loop.quit()

    def run(self) -> None:
        signal.signal(signal.SIGTERM, self.stop)
        signal.signal(signal.SIGINT, self.stop)
        self.loop.run()


if __name__ == "__main__":
    ShutdownGuard().run()
