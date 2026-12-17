"""A pretend music player for demos: MPRIS on D-Bus, made-up songs, no sound.

    python3 mpris.py COVER_DIR [NAME] [paused] [video] [songs=FILE]
NAME is its D-Bus name after org.mpris.MediaPlayer2. (default spotify). Next and Previous
change the song, as in a real player. A video has no album, like a YouTube video in a browser.
FILE is JSON: [["Title", "Artist", "Album", seconds, "/path/cover.png"?], ...].
"""
import asyncio, json, sys, time
from dbus_next import Variant
from dbus_next.aio import MessageBus
from dbus_next.service import PropertyAccess, ServiceInterface, dbus_property, method

COVERS = sys.argv[1]
NAME = sys.argv[2] if len(sys.argv) > 2 else "spotify"
PAUSED = "paused" in sys.argv[3:]
VIDEO = "video" in sys.argv[3:]
SONGS = [
    ("Paper Satellites", "Juniper Coast", "Orbits", 214),
    ("Low Tide Radio", "The Quiet Arcade", "Static Bloom", 187),
    ("Greenhouse Summer", "Mira Vale", "Glasswork", 242),
]
for a in sys.argv[3:]:
    if a.startswith("songs="):
        with open(a[6:]) as f:
            SONGS = [tuple(s) for s in json.load(f)]


class Root(ServiceInterface):
    def __init__(self):
        super().__init__("org.mpris.MediaPlayer2")

    @dbus_property(access=PropertyAccess.READ)
    def Identity(self) -> "s":
        # What the player calls itself, as the Sources tab lists it.
        return {"spotify": "Spotify", "mpv": "mpv"}.get(NAME, "Firefox" if NAME.startswith("firefox") else NAME)

    @dbus_property(access=PropertyAccess.READ)
    def CanRaise(self) -> "b":
        return False

    @dbus_property(access=PropertyAccess.READ)
    def CanQuit(self) -> "b":
        return False

    @dbus_property(access=PropertyAccess.READ)
    def HasTrackList(self) -> "b":
        return False

    @dbus_property(access=PropertyAccess.READ)
    def SupportedUriSchemes(self) -> "as":
        return []

    @dbus_property(access=PropertyAccess.READ)
    def SupportedMimeTypes(self) -> "as":
        return []


class Player(ServiceInterface):
    def __init__(self):
        super().__init__("org.mpris.MediaPlayer2.Player")
        self.song = (0 if NAME == "spotify" else 2 if VIDEO else 1) % len(SONGS)  # each starts on its own song
        self.playing = not PAUSED
        self.started = time.monotonic() - 71  # partway through, so the bar is not empty
        self.paused_at = 71.0
        self.volume = 0.7
        self.loop = "None"
        self.shuffle = False

    def position(self):
        return self.paused_at if not self.playing else time.monotonic() - self.started

    def metadata(self):
        title, artist, album, length, *art = SONGS[self.song]
        art = art[0] if art else f"{COVERS}/cover{self.song % 3 + 1}.png"
        return {"xesam:album": Variant("s", "" if VIDEO else album), **{
            "mpris:trackid": Variant("o", f"/demo/track/{self.song}"),
            "mpris:length": Variant("x", length * 1_000_000),
            "mpris:artUrl": Variant("s", f"file://{art}"),
            "xesam:title": Variant("s", title),
            "xesam:artist": Variant("as", [artist]),
            # A video plays on a site, as in a browser: the Sources tab lists it under that site.
            **({"xesam:url": Variant("s", "https://www.youtube.com/watch?v=demo")} if VIDEO else {}),
        }}

    def changed(self, *names):
        values = {"Metadata": self.metadata(), "PlaybackStatus": self.PlaybackStatus, "Volume": self.volume}
        self.emit_properties_changed({n: values[n] for n in names})

    def go(self, step):
        self.song = (self.song + step) % len(SONGS)
        self.started = time.monotonic() - 3
        self.changed("Metadata")

    @method()
    def Next(self):
        self.go(1)

    @method()
    def Previous(self):
        self.go(-1)

    @method()
    def PlayPause(self):
        if self.playing:
            self.paused_at = self.position()
        else:
            self.started = time.monotonic() - self.paused_at
        self.playing = not self.playing
        self.changed("PlaybackStatus")

    @method()
    def Play(self):
        if not self.playing:
            self.PlayPause()

    @method()
    def Pause(self):
        if self.playing:
            self.PlayPause()

    @method()
    def Stop(self):
        self.Pause()

    @method()
    def Seek(self, offset: "x"):
        pass

    @method()
    def SetPosition(self, track: "o", position: "x"):
        pass

    @dbus_property(access=PropertyAccess.READ)
    def PlaybackStatus(self) -> "s":
        return "Playing" if self.playing else "Paused"

    @dbus_property(access=PropertyAccess.READ)
    def Metadata(self) -> "a{sv}":
        return self.metadata()

    @dbus_property(access=PropertyAccess.READ)
    def Position(self) -> "x":
        return int(self.position() * 1_000_000)

    @dbus_property()
    def Volume(self) -> "d":
        return self.volume

    @Volume.setter
    def Volume(self, v: "d"):
        self.volume = max(0.0, min(1.0, v))

    @dbus_property(access=PropertyAccess.READ)
    def Rate(self) -> "d":
        return 1.0

    @dbus_property(access=PropertyAccess.READ)
    def MinimumRate(self) -> "d":
        return 1.0

    @dbus_property(access=PropertyAccess.READ)
    def MaximumRate(self) -> "d":
        return 1.0

    @dbus_property()
    def LoopStatus(self) -> "s":
        return self.loop

    @LoopStatus.setter
    def LoopStatus(self, v: "s"):
        self.loop = v if v in ("None", "Track", "Playlist") else "None"
        self.emit_properties_changed({"LoopStatus": self.loop})

    @dbus_property()
    def Shuffle(self) -> "b":
        return self.shuffle

    @Shuffle.setter
    def Shuffle(self, v: "b"):
        self.shuffle = v
        self.emit_properties_changed({"Shuffle": self.shuffle})

    @dbus_property(access=PropertyAccess.READ)
    def CanGoNext(self) -> "b":
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanGoPrevious(self) -> "b":
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanPlay(self) -> "b":
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanPause(self) -> "b":
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanSeek(self) -> "b":
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanControl(self) -> "b":
        return True


async def main():
    bus = await MessageBus().connect()
    bus.export("/org/mpris/MediaPlayer2", Root())
    bus.export("/org/mpris/MediaPlayer2", Player())
    await bus.request_name(f"org.mpris.MediaPlayer2.{NAME}")
    await asyncio.Future()


asyncio.run(main())
