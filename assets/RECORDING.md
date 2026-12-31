# Making `demo.gif`

The README's animation is `assets/demo.gif`. It isn't a recording: [`scripts/make-demo.swift`](../scripts/make-demo.swift) draws it frame by frame from the app's own sprites, outfits and session colours. The Touch Bar isn't on the screen, so it can't be captured like a window, and a script gives the same GIF every time.

## Rebuild it

You need `ffmpeg` (`brew install ffmpeg`). Then, from the repo's root:

```bash
make demo
```

Run it again whenever sprites or hats change.

## Change the story

Everything that happens is in the tables at the top of the script, in seconds:

- `actors`: each Clawd, with his colour, when he's on stage, which sprite he shows when, and where he walks. `small: true` makes him a subagent.
- `terminals`: the three windows, with their lines and status.
- `captions`: the line at the bottom.
- `tap`: when the finger lands, and on whom.

To check one moment without rendering everything, ask for a still at that second (after `make demo` has built the tool):

```bash
.build/demo/make-demo . /tmp/still.png 11.5
```

Things to keep true to the app:

- Give each Clawd the sprite the app shows for what his terminal says (see the tables under [What it does](../README.md#what-it-does)).
- Two Clawds high-five with their centres 88 pixels apart, for 1.6 seconds.
- Keep the last frame like the first, a lone sleeping Clawd, so the loop has no jump.

Keep the GIF under 5 MB so GitHub shows it quickly.

## The showcase GIFs

`assets/new-clawds.gif` (the original sprites, named), `assets/colours.gif` (the sixteen session colours, walking) and `assets/playtime.gif` (football with goals, a skateboard, a dance, a sleepwalker) are drawn the same way by [`scripts/make-showcase.swift`](../scripts/make-showcase.swift), with the app's own walking legs, colours and ball physics. It writes the GIFs with ImageIO, so it needs no `ffmpeg`:

```bash
make showcase
```

