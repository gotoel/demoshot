"""A pretend UPower for demos: the same batteries on every machine.

    DBUS_SYSTEM_BUS_ADDRESS=... python3 upower.py [FILE]
Runs on a private bus standing in for the system bus, so the PC's own devices never show.
FILE is JSON: [["path-name", upower-type, "Model", percent, state], ...] (see DEVICES).
"""
import asyncio, json, sys
from dbus_next import BusType, Variant
from dbus_next.aio import MessageBus
from dbus_next.service import PropertyAccess, ServiceInterface, dbus_property, method, signal

# (path name, UPower type, model, percent, state): types 17 headset, 5 mouse, 12 gaming input;
# state 2 discharging, 1 charging.
DEVICES = [
    ("headset", 17, "Wireless Headset", 78.0, 2),
    ("mouse", 5, "Wireless Mouse", 64.0, 2),
    ("controller", 12, "Controller", 91.0, 1),
]
if len(sys.argv) > 1:
    with open(sys.argv[1]) as f:
        DEVICES = [tuple(d) for d in json.load(f)]
BASE = "/org/freedesktop/UPower/devices/"


def make_device(name, kind, model, percent, state):
    props = {
        "NativePath": ("s", f"demo_{name}"), "Vendor": ("s", "Demo"), "Model": ("s", model),
        "Serial": ("s", ""), "UpdateTime": ("t", 0), "Type": ("u", kind), "PowerSupply": ("b", False),
        "HasHistory": ("b", False), "HasStatistics": ("b", False), "Online": ("b", False),
        "Energy": ("d", 0.0), "EnergyEmpty": ("d", 0.0), "EnergyFull": ("d", 0.0),
        "EnergyFullDesign": ("d", 0.0), "EnergyRate": ("d", 0.0), "Voltage": ("d", 0.0),
        "ChargeCycles": ("i", -1), "Luminosity": ("d", 0.0), "TimeToEmpty": ("x", 0), "TimeToFull": ("x", 0),
        "Percentage": ("d", percent), "Temperature": ("d", 0.0), "IsPresent": ("b", True),
        "State": ("u", state), "IsRechargeable": ("b", True), "Capacity": ("d", 100.0),
        "Technology": ("u", 0), "WarningLevel": ("u", 1), "BatteryLevel": ("u", 1),
        "IconName": ("s", "battery-good-symbolic"),
    }
    attrs = {}
    def getter(key, sig, value):
        def get(self):
            return value
        get.__annotations__ = {"return": sig}  # the D-Bus signature
        get.__name__ = key  # dbus-next finds the getter on the object by this name
        return get

    for key, (sig, value) in props.items():
        attrs[key] = dbus_property(access=PropertyAccess.READ, name=key)(getter(key, sig, value))
    cls = type(f"Device_{name}", (ServiceInterface,), attrs)
    obj = cls.__new__(cls)
    ServiceInterface.__init__(obj, "org.freedesktop.UPower.Device")
    return obj


class UPower(ServiceInterface):
    def __init__(self):
        super().__init__("org.freedesktop.UPower")

    @method()
    def EnumerateDevices(self) -> "ao":
        return [BASE + d[0] for d in DEVICES]

    @method()
    def GetDisplayDevice(self) -> "o":
        return BASE + "DisplayDevice"

    @method()
    def GetCriticalAction(self) -> "s":
        return "HybridSleep"

    @signal()
    def DeviceAdded(self) -> "o":
        return ""

    @signal()
    def DeviceRemoved(self) -> "o":
        return ""

    @dbus_property(access=PropertyAccess.READ)
    def DaemonVersion(self) -> "s":
        return "1.90.0"

    @dbus_property(access=PropertyAccess.READ)
    def OnBattery(self) -> "b":
        return False

    @dbus_property(access=PropertyAccess.READ)
    def LidIsClosed(self) -> "b":
        return False

    @dbus_property(access=PropertyAccess.READ)
    def LidIsPresent(self) -> "b":
        return False


async def main():
    bus = await MessageBus(bus_type=BusType.SYSTEM).connect()
    bus.export("/org/freedesktop/UPower", UPower())
    # The display device: what a desktop shows for "the" battery; none here (no laptop).
    bus.export(BASE + "DisplayDevice", make_device("display", 0, "", 0.0, 0))
    for d in DEVICES:
        bus.export(BASE + d[0], make_device(*d))
    await bus.request_name("org.freedesktop.UPower")
    await asyncio.get_running_loop().create_future()


asyncio.run(main())
