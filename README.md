# demoshot

[![CI](https://github.com/gotoel/demoshot/actions/workflows/ci.yml/badge.svg)](https://github.com/gotoel/demoshot/actions/workflows/ci.yml)

Scripted demo GIFs and videos of Linux apps.

<img src="docs/hero.gif" width="800" alt="A scene script drives the notchd notch on a hidden desktop while it records, then the recording appears as the GIF on a project page">

## Highlights

- **Off screen.** Each run gets its own headless desktop, D-Bus session and empty home folder.
  Your desktop, name and files never show.
- **The same every time.** Fixed fonts, backdrops and window positions; pretend music players and
  batteries instead of your own.
- **Any app.** Wayland windows, shell widgets (bars, docks, notches) and web pages, driven with a
  real pointer and keyboard.
- **Light.** No GPU. Runs at the lowest CPU priority, or on a few cores with `--cpus 2`.
- **GIF, MP4, WebM and PNG**, plus a contact sheet per recording to check it at a glance.

## Install

```bash
nix run github:gotoel/demoshot -- page.sh
```

As a flake input: `inputs.demoshot.url = "github:gotoel/demoshot";`. Without Nix, see the
[Reference](docs/reference.md#without-nix).

## Example

Scenes are written in demoscript: plain bash plus demoshot's helpers, so anything a shell can do,
a scene can too.

This one fills in a real sign-up page (shadcn/ui), with a close-up: name and email are typed, the
camera moves in on the passwords while they are typed, then back out for the button.

```bash
# signup.sh
cursor=1
width=1280

declare -A at=([name]="640 246" [email]="640 342" [password]="552 437" [confirm]="727 437" [create]="640 534")
fill() { glide ${at[$1]} && click; write "$2"; }

setup() {
  browser "file://$PWD/signup/index.html"
  settle
}

scene_signup() {
  record signup
  fill name 'Ada Lovelace'
  fill email 'ada@example.com'
  zoom --rect 473 387 334 100     # the passwords
  fill password 'analytical'
  fill confirm 'analytical'
  zoom out
  glide ${at[create]} && click
  sleep 1.4 && stop
}
```

```
$ demoshot signup.sh
demoshot-out/signup.gif   3.5M  1280x720  17.3s
took 30 s; contact sheets and logs: ~/.cache/demoshot/last
```

<img src="docs/signup.gif" width="800" alt="The scene's lines fly to a sign-up page as they run: name and email are typed, the camera moves in on the passwords while they are typed, then out as Create Account is pressed">

## For coding agents

demoshot works well for coding agents: it needs no screen, prints one line per file it writes,
and leaves pictures to check the result with, so an agent can record, look and fix a demo with
nobody watching.

- **One page to learn it.** `demoshot guide` prints the demoscript format, the helpers used most,
  how to check a take and what common failures mean. Agents that load skills can use
  [skills/demoshot](skills/demoshot/SKILL.md).
- **A starting point.** `demoshot init` writes a starter demoscript and prints the flake lines
  that add a `media` app, so `nix run .#media` records a project's demos.
- **Check without watching.** After every run, `~/.cache/demoshot/last` holds an 8-frame contact
  sheet per recording, the screen at the moment a scene failed, and each app's log. `--check`
  makes only the sheets.
- **Before and after for pull requests.** Record the same scenes on the base branch and on the
  change, then `demoshot compare` pairs them into labelled GIFs.

```
demoshot guide
demoshot init                                  # docs/demo/scenes.sh
demoshot --check docs/demo/scenes.sh hero      # then look at ~/.cache/demoshot/last/hero.sheet.jpg
demoshot docs/demo/scenes.sh hero
```

Working on demoshot itself: see [AGENTS.md](AGENTS.md).

## Documentation

Every setting and helper: [Reference](docs/reference.md).
Used by [notchd](https://github.com/gotoel/notchd) for its README.

## License

MIT
