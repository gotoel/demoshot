# Reference

Scenes are written in demoscript: plain bash plus demoshot's [helpers](#helpers). A demoscript file
sets [settings](#settings) at its top level and defines functions: `setup` (optional, runs once),
`scene_NAME` (one per recording) and `teardown` (optional). Each scene runs
in its own subshell with `set -e`: the first failing command fails that scene, and the others still
run.

Coordinates are logical pixels on a `screen`-sized desktop (1280x720 by default). Recordings are
`scale` times sharper (2 by default).

## Command

```
demoshot [options] DEMOSCRIPT [scene ...]
```

| Option | |
|---|---|
| `-o, --out DIR` | where recordings go (default `./demoshot-out`) |
| `--check` | record nothing to the out folder; only make contact sheets |
| `--list` | list the file's scenes |
| `--cpus N` | use at most N cores (it always runs at the lowest priority) |
| `--timeout S` | give up after S seconds (default 600) |
| `--keep DIR` | keep the work folder: raw clips, logs |

Each run prints one line per file, then where its logs are:

```
demoshot-out/hello.gif   40K  1336x304  5.2s
took 7 s; contact sheets and logs: ~/.cache/demoshot/last
```

Other commands:

| | |
|---|---|
| `demoshot guide` | a one-page guide, for people and coding agents |
| `demoshot init [FILE]` | write a starter scenes file (default `docs/demo/scenes.sh`) and print a flake snippet |
| `demoshot compare BEFORE AFTER [-o DIR]` | pair same-named recordings of two runs into labelled before/after GIFs (and MP4s, PNGs); `--side`, `--stack`, `--labels A,B`, `--width PX`; contact sheets in `~/.cache/demoshot/compare` |

`~/.cache/demoshot/last` holds, for the last run: a contact sheet per recording (8 frames,
`NAME.sheet.jpg`), the log of every app started with `launch` or `app`, `stage.log`, and a
screenshot of the screen when a scene failed (`failed-SCENE.png`).

## Settings

Set at the top of the file.

| Setting | Default | |
|---|---|---|
| `screen` | `1280x720` | desktop size |
| `scale` | `2` | pixels per logical pixel |
| `backdrop` | `aurora` | `aurora` `ember` `ocean` `forest` `dusk` `paper`, a colour like `#1e1e2e`, or a picture |
| `seed` | `4` | another seed, another backdrop |
| `fps` | `30` | frames a second |
| `formats` | `gif` | any of `gif,mp4,webm` |
| `quality` | `90` | 1-100 |
| `width` | | scale recordings down to this width |
| `cursor` | `0` | `1` shows the pointer |
| `cursor_size` | `32` | the pointer's size |
| `pointer_speed` | `1` | how fast `glide` moves; `1.5` is half as fast again, `0.7` slower |
| `pointer_arc` | `1` | how much `glide` curves; `0` is a straight line |
| `pointer_overshoot` | `1` | `0`: `glide` never goes past its target on long moves |
| `xwayland` | `0` | `1` runs X11 apps |
| `fonts` | `()` | font folders to add to Inter and DejaVu |

## Helpers

### Recording

| | |
|---|---|
| `record NAME [where] [--fps N] [--as gif,mp4] [--quality Q] [--width PX]` | start filming |
| `stop` | stop filming |
| `offcamera CMD...` | run CMD and cut its time out of the recording |
| `zoom NAME [S]` | move the camera in on window NAME (eased, S seconds, default 0.6) |
| `zoom X Y [FACTOR] [S]` | move the camera in on a screen point, FACTOR times closer (default 2) |
| `zoom out [S]` | back to the whole picture |
| `still NAME [where]` | a PNG, saved with the recordings |
| `peek NAME [where]` | a PNG for checking a layout, saved only in `~/.cache/demoshot/last` |

`where` is one of: nothing (the whole screen), `--top W H` (top centre), `--center W H`,
`--at X Y W H`, `--window NAME [PAD]`.

### Apps and windows

| | |
|---|---|
| `app NAME CMD...` | start an app, wait for its window and call it NAME |
| `browser URL` | open a page in Firefox (on your path, or in `extraPackages`), filling the screen; window `browser` |
| `launch NAME CMD...` | start anything in the background (output in `NAME.log`) |
| `wait_window NAME [S]` | wait for a window whose app id is NAME, and call it NAME |
| `place NAME X Y W H` | move and size a window |
| `center NAME [W H]` | centre a window |
| `focus NAME`, `close NAME`, `fullscreen NAME` | |
| `window_rect NAME` | print its `x y width height` |
| `backdrop PRESET [SEED]` | change the backdrop |

Windows float: they go where you put them.

### Waiting

| | |
|---|---|
| `wait_for [-t S] WHAT CMD...` | until CMD succeeds (default 10 s) |
| `wait_bus NAME [S]` | until NAME is on the session bus |
| `wait_file PATH [S]` | until PATH exists |
| `settle [S] [where]` | until the screen stops changing |

### Pointer and keyboard

| | |
|---|---|
| `move X Y` | put the pointer there |
| `glide X Y [S]` | move it there smoothly (default 0.4 s) |
| `click [BUTTON]` | 1 left, 2 middle, 3 right |
| `dclick` | a double click |
| `scroll up\|down [N]` | |
| `write TEXT [S]` | type TEXT, a key every S seconds (default 0.06) |
| `key KEY...` | `enter`, `tab`, `ctrl-a`, `alt-f4`... |

### Pretend services

| | |
|---|---|
| `fake_player NAME [paused] [video] [songs=FILE]` | a music player on MPRIS (`org.mpris.MediaPlayer2.NAME`) with made-up songs and covers |
| `player NAME METHOD` | call `Next`, `Previous`, `PlayPause`... on it |
| `fake_upower [FILE]` | batteries: a headset, a mouse, a controller |
| `system_bus` | a private bus standing in for the system bus |

## The hidden desktop

Each run starts its own headless [sway](https://swaywm.org) with no GPU, its own D-Bus session,
an empty home folder (no personal names, paths or settings in a recording) and only the fonts you
give it. Nothing shows on your screen. `$HOME`, `$XDG_CONFIG_HOME` and the other XDG folders point
into that home, so a scene can write an app's config there before starting it.

Input goes through a local VNC connection ([wayvnc](https://github.com/any1/wayvnc)), started on
first use.

## With Nix

```nix
inputs.demoshot.url = "github:gotoel/demoshot";

# your app, the tools your scenes run, extra fonts:
demoshot.packages.${system}.default.override {
  extraPackages = [ myapp pkgs.foot ];
  fontPackages = [ pkgs.jetbrains-mono ];
}
```

## Without Nix

Run `bin/demoshot` from a checkout. It needs bash, foot, sway, wf-recorder, wayvnc, grim, jq, ffmpeg,
gifski, dbus, bc, and Python 3 with dbus-next, Pillow and vncdotool. Set `DEMOSHOT_FONTS` to the
font folders to use.

### Close-ups

`zoom` moves the camera while recording; it is applied when the clip is encoded, so it costs
nothing while filming. The camera moves like a spring with no bounce (1.4 s by default) and leaves
a third of room around what it closes in on. Recordings are `scale` times the screen's pixels, so
a close-up up to that factor stays sharp. examples/signup.sh, on a real sign-up page:

```bash
scene_signup() {
  record signup
  fill name 'Ada Lovelace'          # glide, click, write
  fill email 'ada@example.com'
  zoom --rect 473 387 334 100       # in on the passwords
  fill password 'analytical'
  fill confirm 'analytical'
  zoom out                          # back out for the button
  pick create
  sleep 1 && stop
}
```
