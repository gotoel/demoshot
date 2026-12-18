# For AI coding agents

To use demoshot (record demos, README media, before/after media for a pull request), read the
guide first. It is one page:

```
bin/demoshot guide        # from this repository
demoshot guide            # once installed
nix run github:gotoel/demoshot -- guide
```

The same text is in [lib/guide.md](lib/guide.md); every setting and helper is in
[docs/reference.md](docs/reference.md). A skill for agents that load skills is in
[skills/demoshot/SKILL.md](skills/demoshot/SKILL.md).

## Working on demoshot itself

- `bin/demoshot`: the command. `lib/stage.sh`: the helpers scenes call, run inside the desktop.
  `lib/encode.sh`: clips to GIF/MP4/WebM and contact sheets. `lib/compare.sh`: before/after.
  `lib/init.sh` and `lib/starter.sh`: `demoshot init`. `nix/package.nix`: the package.
- Build: `nix build --max-jobs 1 --cores 2`. Try a change: `result/bin/demoshot --check demo/hello.sh`,
  then look at `~/.cache/demoshot/last/hello.sheet.jpg`.
- Keep CPU use low: the machine may be in use. demoshot runs at the lowest priority; add `--cpus 2`.
- New helpers go in lib/stage.sh with a one-line comment, and in docs/reference.md.
- Docs: short, plain words, no emojis.
