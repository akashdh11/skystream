#!/usr/bin/env python3
"""Unlocks the session's login keyring with the password read from stdin, which ubuntu-round.sh pipes in from the
person running it. Nothing here keeps or prints it."""
import sys
from gi.repository import Gio, GLib

password = sys.stdin.buffer.read().rstrip(b"\n")
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
NAME, ROOT = "org.freedesktop.secrets", "/org/freedesktop/secrets"
session = bus.call_sync(NAME, ROOT, "org.freedesktop.Secret.Service", "OpenSession",
                        GLib.Variant("(sv)", ("plain", GLib.Variant("s", ""))),
                        GLib.VariantType("(vo)"), Gio.DBusCallFlags.NONE, -1, None).unpack()[1]
bus.call_sync(NAME, ROOT, "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface", "UnlockWithMasterPassword",
              GLib.Variant("(o(oayays))", (ROOT + "/collection/login", (session, b"", password, "text/plain"))),
              None, Gio.DBusCallFlags.NONE, -1, None)
del password
locked = bus.call_sync(NAME, ROOT + "/collection/login", "org.freedesktop.DBus.Properties", "Get",
                       GLib.Variant("(ss)", ("org.freedesktop.Secret.Collection", "Locked")),
                       GLib.VariantType("(v)"), Gio.DBusCallFlags.NONE, -1, None).unpack()[0]
print("login keyring locked:", locked)
