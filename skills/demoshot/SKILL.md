---
name: demoshot
description: Record scripted demos of a Linux app (GIF, MP4, PNG) on a hidden desktop with demoshot, for README media or before/after media in a pull request. Use when asked to make, update or compare screenshots, GIFs or demo videos of a Linux desktop or terminal app, or when a project has a demoshot demoscript or a `media` flake app.
---

# demoshot

1. Learn it in one step: run `demoshot guide` (or `nix run github:gotoel/demoshot -- guide`).
   It covers the demoscript format, the main helpers, checking results and common failures.
2. Find the project's setup: a `media` app in flake.nix (`nix run .#media`) and a demoscript
   (often docs/demo/scenes.sh). If there is none, `demoshot init` writes a starter demoscript and
   prints the flake snippet.
3. Iterate with `--check` and only the scenes you need:
   `nix run .#media -- --check hero` or `demoshot --check FILE hero`.
4. Check results by looking at `~/.cache/demoshot/last/NAME.sheet.jpg` (8 frames in one image),
   not by opening the GIF. On failure read `stage.log`, the app's log and `failed-SCENE.png` there.
5. Record for real (drop `--check`). Each written file is printed on its own line.

## Before/after for a pull request

```
git worktree add /tmp/base origin/main
(cd /tmp/base && nix run .#media -- --out /tmp/pr-media/before SCENE)
nix run .#media -- --out /tmp/pr-media/after SCENE
demoshot compare /tmp/pr-media/before /tmp/pr-media/after -o /tmp/pr-media/compare
```

Check `~/.cache/demoshot/compare/SCENE.sheet.jpg`, then give the user the paths: the files are
added to the PR description by hand. The project may have its own recipe (see its docs/demo).

## Keep it cheap

Run named scenes only, use `--check` while iterating, read contact sheets instead of GIFs, and
add `--cpus 2` on a shared machine.
