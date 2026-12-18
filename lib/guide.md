# demoshot guide

demoshot records scripted demos of Linux apps (GIF, MP4, WebM, PNG) on a hidden headless
desktop (sway). Nothing shows on screen, the home folder is empty and fonts are fixed, so a
recording comes out the same on every machine. Use it for README media and for before/after
media in pull requests. Full reference: docs/reference.md in the demoshot repository.

## Run it

```
demoshot [--out DIR] [--check] DEMOSCRIPT [scene ...]    record (default out: ./demoshot-out)
demoshot init [FILE]                                     starter demoscript + flake snippet
demoshot compare BEFORE AFTER [-o DIR]                   before/after media for a PR
demoshot guide                                           this page
```

Without it installed: `nix run github:gotoel/demoshot -- ARGS`. In a project that has a media
app (look for `apps.media` in flake.nix, or a demoscript such as docs/demo/scenes.sh), use that:
`nix run .#media -- [--check] [--out DIR] [scene ...]`. It already knows the app and the out folder.

Output: one line per file (`docs/hero.gif  1.3M  1280x840  7.0s`), then a line naming
`~/.cache/demoshot/last`. Exit status is non-zero if any scene failed.

## A demoscript

Scenes are written in demoscript: plain bash plus the helpers below. Settings at the top, then
functions. `setup` runs once, each `scene_NAME` makes NAME.gif.
It runs from its own folder, in a fresh home (`$HOME`, `$XDG_CONFIG_HOME` are empty and yours).

```bash
screen=1280x720   # logical pixels; recordings are 2x sharper (scale=2)
formats=gif,mp4   # also: webm
width=1280        # optional: scale recordings down (smaller files)

setup() {
  app main myapp --some-flag    # start it, wait for its first window, call it "main"
  place main 100 80 900 560     # or: center main 900 560
  settle                        # until the screen stops changing
}

scene_open_menu() {
  record open_menu --window main 30   # film the window plus 30 px around it
  glide 400 300 && click
  sleep 1
  key ctrl-s
  sleep 1
  stop
}
```

## The helpers you will use most

| Helper | |
|---|---|
| `app NAME CMD...` | start an app, wait for its first window, name it NAME |
| `place NAME X Y W H`, `center NAME [W H]` | position a window (all windows float) |
| `record NAME [where]` ... `stop` | film; where: none (whole screen), `--window NAME [PAD]`, `--top W H`, `--center W H`, `--at X Y W H` |
| `sleep S` | let the viewer see it; timing in the clip is real time |
| `settle [S]` | wait until the screen is still (pages, apps loading) |
| `wait_for [-t S] WHAT CMD...` | wait until CMD succeeds (default 10 s) |
| `glide X Y [S]`, `click [BTN]`, `dclick`, `scroll up\|down [N]` | pointer (set `cursor=1` to show it); glide moves like a hand, on a curve |
| `drag X Y [X Y...] [S]` | hold the left button through the points: draw, select, move |
| `write TEXT`, `key KEY...` | type text; keys like `enter`, `tab`, `ctrl-a` |
| `still NAME [where]` | a PNG saved with the recordings |
| `peek NAME [where]` | a PNG for you to check a layout; only in ~/.cache/demoshot/last |
| `offcamera CMD...` | run CMD and cut its time out of the clip |
| `zoom X Y [F]`, `zoom --rect X Y W H`, `zoom out` | move the camera in on a spot or an area (applied at encode, free while filming) |
| `mark TEXT [X Y [W H]]` | note a moment; written to NAME.marks.json for overlays and captions |

Also: `gset SCHEMA KEY VALUE` (app settings, GSettings), `launch NAME CMD` (background process,
log in NAME.log), `wait_window NAME` (window by app id), `browser URL`, `backdrop PRESET`,
`fake_player NAME` (MPRIS music player), `fake_upower` (batteries), `system_bus`. Settings:
`backdrop`, `fps`, `quality`, `cursor`, `cursor_size`, `pointer_speed`, `pointer_arc`,
`pointer_overshoot`, `xwayland=1` for X11 apps, `fonts=(dir ...)`. All in the reference.

## Check results without watching them

Do not open GIFs frame by frame. After every run, `~/.cache/demoshot/last` holds:

- `NAME.sheet.jpg`: 8 frames of each recording in one small image. Look at this first.
- `failed-SCENE.png`: the screen when a scene failed.
- `stage.log`: each step with a timestamp, and the line that failed.
- `APP.log`: output of each app started with `app` or `launch`.
- `NAME.png`: each `peek` and `still`.

While writing scenes, run with `--check`: same run, but only contact sheets, nothing written to
the out folder. Add `peek` calls to check a layout before recording it.

## Before/after media for a pull request

Record the same scenes twice, once with the base version of the app and once with the PR's,
then pair them. If the project has its own recipe (for example docs/demo/README.md), use it.
Otherwise:

```
# 1. before: the base branch, in a separate worktree
git worktree add /tmp/base origin/main
(cd /tmp/base && nix run .#media -- --out /tmp/pr-media/before hero)
# 2. after: this branch
nix run .#media -- --out /tmp/pr-media/after hero
# 3. pair them
demoshot compare /tmp/pr-media/before /tmp/pr-media/after -o /tmp/pr-media/compare
```

`compare` pairs same-named files and writes one GIF per pair with both clips playing together,
labelled Before and After (stacked for wide clips, side by side for tall ones; `--side`,
`--stack`), plus MP4 when both sides have MP4, and PNG for stills. Identical pairs are skipped.
It prints one line per file and a contact sheet folder (`~/.cache/demoshot/compare`): check it
there. Name only the scenes the PR changes. Keep GIFs for PRs under 10 MB (`--width 1000`).
To show them, drag the files into the PR description on the web (there is no command for
that), or ask the owner where media go. Commit them only when the README itself changes.

## Common failures

| Symptom | Fix |
|---|---|
| `timed out ... waiting for a window from X` | the app did not start: read `~/.cache/demoshot/last/NAME.log`. Not on PATH? With Nix, add it to `extraPackages` |
| `timed out ... waiting for window X` (wait_window) | X must be the app id. Use `app NAME CMD` instead, which takes any new window |
| X11-only app never shows a window | set `xwayland=1` |
| app crashes on GPU or GL errors | there is no GPU: try `LIBGL_ALWAYS_SOFTWARE=1`, or the app's software rendering flag |
| first frames blank or half drawn | `settle` (or `sleep`) before `record` |
| text in the wrong font, or boxes | add the font: `fonts=(dir)` or Nix `fontPackages` |
| `no window NAME` from record | record `--window` needs a window named by `app` or `wait_window` |
| `the stage stopped early` | `setup` failed: see the end of `stage.log`; no scene ran |
| `timed out after 600s` | a wait never finished; use `--timeout S` only if the demo is truly long |
| pointer clicks miss | coordinates are logical pixels on `screen` (1280x720), not recording pixels |

## Keep it cheap

- Name scenes to run only those: `demoshot FILE hero`.
- Iterate with `--check` and contact sheets; record for real once.
- Read one `NAME.sheet.jpg` instead of extracting frames from a GIF.
- It runs at the lowest priority; add `--cpus 2` on a shared machine.
- Short clips (3 to 8 s) and `width=` keep files small; `formats=gif` unless MP4 is wanted.
