"""Check real Device presence signals on a private bus using fake sensor events."""

import os
import pathlib
import subprocess
import sys
import tempfile
import time

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib


SERVICE = "net.reactivated.Fprint"
DEVICE = SERVICE + ".Device"
MANAGER = SERVICE + ".Manager"
PROPERTIES = "org.freedesktop.DBus.Properties"
PATH = "/net/reactivated/Device/0"
NEEDED = "finger-needed"
PRESENT = "finger-present"
ADDRESS = os.environ["DBUS_SESSION_BUS_ADDRESS"]
BINARY = str(pathlib.Path(sys.argv[1]).resolve())


def connect():
    return dbus.bus.BusConnection(ADDRESS)


def wait_for(get_result, description):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        result = get_result()
        if result is not None:
            return result
        time.sleep(0.01)
    raise AssertionError(f"Timed out: {description}")


def check_presence(fixture):
    observer = dbus.bus.BusConnection(ADDRESS, mainloop=DBusGMainLoop())
    context = GLib.MainContext.default()
    changes = []
    statuses = []

    def ready():
        assert fixture.poll() is None, "Device fixture exited"
        try:
            obj = observer.get_object(SERVICE, PATH, introspect=False)
            props = dbus.Interface(obj, PROPERTIES)
            props.Get(DEVICE, NEEDED, timeout=1)
            return props
        except dbus.DBusException:
            return None

    def properties_changed(interface, changed, invalidated, message):
        changes.append((message.get_signature(), interface, dict(changed), list(invalidated)))

    def pump():
        assert fixture.poll() is None, "Device fixture exited"
        while context.pending():
            context.iteration(False)

    def expect_changes(*expected):
        def received():
            pump()
            return changes[:] if len(changes) >= len(expected) else None

        actual = wait_for(received, f"presence signals {expected}")
        assert actual == [("sa{sv}as", DEVICE, delta, []) for delta in expected], actual
        for _, _, changed, _ in actual:
            assert all(isinstance(value, dbus.Boolean) for value in changed.values()), actual
        changes.clear()

    def expect_state(needed, present):
        state = {NEEDED: needed, PRESENT: present}
        all_props = props.GetAll(DEVICE, timeout=2)
        for name, value in state.items():
            assert all_props[name] == props.Get(DEVICE, name, timeout=2) == value, all_props

    def sensor(command):
        fixture.stdin.write(command)
        fixture.stdin.flush()

    def claim(bus):
        device = dbus.Interface(bus.get_object(SERVICE, PATH, introspect=False), DEVICE)
        device.Claim("", timeout=2)
        return device

    def start(device):
        device.VerifyStart("any", timeout=2)
        expect_changes({NEEDED: True})
        expect_state(True, False)

    props = wait_for(ready, "Device D-Bus object")
    observer.add_signal_receiver(
        properties_changed, "PropertiesChanged", PROPERTIES, SERVICE, PATH,
        message_keyword="message",
    )
    observer.add_signal_receiver(
        lambda status, done: statuses.append((status, done)),
        "VerifyStatus", DEVICE, SERVICE, PATH,
    )
    expect_state(False, False)
    bus = connect()
    device = claim(bus)
    start(device)
    sensor(b"d")
    expect_changes({PRESENT: True})
    expect_state(True, True)

    # A duplicate down must not emit anything. Seeing the image/retry ensures
    # the fixture and provider processed that earlier duplicate as well.
    sensor(b"di")
    expect_changes({PRESENT: False})

    def retry_status():
        pump()
        return statuses if statuses else None

    assert wait_for(retry_status, "synthetic image retry") == [("verify-retry-scan", False)]
    expect_state(True, False)
    expect_changes()

    sensor(b"d")
    expect_changes({PRESENT: True})
    device.VerifyStop(timeout=2)
    expect_changes({NEEDED: False, PRESENT: False})
    expect_state(False, False)
    device.Release(timeout=2)
    device = claim(bus)
    start(device)  # No duplicate clears from releasing the idle claim.
    device.Release(timeout=2)
    expect_changes({NEEDED: False})
    expect_state(False, False)
    device = claim(bus)
    start(device)
    sensor(b"d")
    expect_changes({PRESENT: True})
    device.Release(timeout=2)
    expect_changes({NEEDED: False, PRESENT: False})
    expect_state(False, False)
    device = claim(bus)
    start(device)
    sensor(b"d")
    expect_changes({PRESENT: True})
    bus.close()
    expect_changes({NEEDED: False, PRESENT: False})
    expect_state(False, False)

    bus = connect()
    device = claim(bus)
    start(device)
    sensor(b"d")
    expect_changes({PRESENT: True})
    sensor(b"x")  # The device task is removed, as on USB teardown.
    expect_changes({NEEDED: False, PRESENT: False})
    manager = dbus.Interface(
        observer.get_object(SERVICE, "/net/reactivated/Fprint/Manager", introspect=False),
        MANAGER,
    )
    assert manager.GetDevices(timeout=2) == []
    expect_changes()
    bus.close()
    observer.close()


with tempfile.TemporaryDirectory() as directory:
    with open(pathlib.Path(directory) / "fixture.log", "w+") as log:
        fixture = subprocess.Popen(
            [BINARY, "--fake-presence"], cwd=directory,
            stdin=subprocess.PIPE, stdout=log, stderr=log,
        )
        try:
            check_presence(fixture)
            print("Presence transitions, duplicate suppression and stop/release/disconnect clears passed")
        except Exception:
            log.seek(0)
            print(log.read(), file=sys.stderr)
            raise
        finally:
            fixture.terminate()
            try:
                fixture.wait(timeout=5)
            except subprocess.TimeoutExpired:
                fixture.kill()
                fixture.wait()
