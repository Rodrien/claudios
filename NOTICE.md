# NOTICE

`claudios` (formerly `clawd-touchbar`) is a derivative work that uses animated sprites from upstream open-source projects. This file preserves attribution and license inheritance.

## Clawd animated sprites

Most of the animated GIF sprites in `Resources/sprites/` come from (ten are original to this project, see [Original sprites](#original-sprites)):

**[`rullerzhou-afk/clawd-on-desk`](https://github.com/rullerzhou-afk/clawd-on-desk)** — Copyright © rullerzhou. Licensed under **AGPL-3.0**.

Claudios uses a *pool* mapping: each state has 1–4 GIFs in a per-state subdirectory under `Resources/sprites/`. On each state transition the animator round-robins through the pool, giving Clawd visual variety even when staying in one state.

| State | Pool members (per-state subdirectory) |
|---|---|
| `waking/` | `clawd-react-double-jump.gif` (alert "!" pose) |
| `idle/` | `clawd-headphones-groove.gif` (chill with headphones), `clawd-bubble.gif`, `clawd-idle-reading.gif`, `clawd-conducting.gif`, `clawd-juggling.gif`* |
| `thinking/` | `clawd-thinking.gif`, `clawd-debugger.gif`, `clawd-pondering.gif`* (scratching his head) |
| `working/` | `clawd-typing.gif` (keyboard), `clawd-building.gif` (hard hat + hammer), `clawd-sweeping.gif` (broom), `clawd-carrying.gif` (briefcase), `clawd-searching.gif`* (magnifying glass) |
| `happy/` | `clawd-happy.gif`, `clawd-party.gif`* (confetti) |
| `error/` | `clawd-error.gif` ("ERROR" text + downed Clawd), `clawd-dizzy.gif`* (X eyes, stars circling) |
| `notification/` | `clawd-notification.gif`, `clawd-waving.gif`* (waving, question mark; both show `asking`) |
| `sleeping/` | `clawd-dozing.gif` (standing, eyes shut, breathing), `clawd-sleepwalking.gif`* (arms out, shuffling, floating "z"s), `clawd-sleepwalking-teddy.gif`* (with a teddy bear) |

\* Original to this project, see below. Upstream's `clawd-sleeping.gif` (curled up on the floor) was retired when Clawds started walking in every state: a curled-up Clawd sliding along looked wrong. Its SVG is still in `Resources/upstream-svgs/clawd-sleeping.svg`.

Each GIF is 302×300 pixels at source, cropped to its non-transparent union bounding box across all frames (typical result: 100–200 px on the shorter dimension, preserving the character at usable Touch Bar size). One sprite has been modified: `working/clawd-typing.gif` had a solid green `(0,255,0)` chroma-key background replaced with full transparency. No other edits to original animations.

`sleeping/clawd-dozing.gif` has no upstream GIF. It was rendered here from upstream's `assets/svg/clawd-idle-doze.svg` (preserved as `Resources/upstream-svgs/clawd-idle-doze.svg`) with [`scripts/svg2gif.swift`](scripts/svg2gif.swift): one 4-second loop at 15 fps at the same pixel scale as the other sprites, with the ground shadow hidden. The animation itself is unchanged.

For traceability, the original SVG sources (from which the upstream author generated these GIFs) are preserved in `Resources/upstream-svgs/`. `clawd-conducting` is GIF-only in the upstream and has no SVG source.

Per AGPL-3.0 §5, this project's combined source is licensed under AGPL-3.0 (see [`LICENSE`](LICENSE)). The complete source — including these forked GIFs and SVGs — is publicly available at `github.com/b-barri/clawd-touchbar`.

## Original sprites

Ten sprites were drawn for this project in the upstream style (same body, colours and pixel grid) and are licensed with the rest of it under AGPL-3.0: `sleeping/clawd-sleepwalking.gif`, `idle/clawd-juggling.gif`, `working/clawd-searching.gif`, `happy/clawd-party.gif`, `notification/clawd-waving.gif` (asking), `sleeping/clawd-sleepwalking-teddy.gif`, `error/clawd-dizzy.gif`, `thinking/clawd-pondering.gif`, and, for tricks rather than a state, `play/clawd-skateboarding.gif` and `play/clawd-dancing.gif`. Their CSS-animated SVG sources are next to upstream's in `Resources/upstream-svgs/` (`clawd-sleepwalking.svg`, `clawd-juggling.svg`, `clawd-searching.svg`, `clawd-party.svg`, `clawd-waving.svg`, `clawd-sleepwalking-teddy.svg`, `clawd-dizzy.svg`, `clawd-pondering.svg`, `clawd-skateboarding.svg`, `clawd-dancing.svg`), each marked as original in a comment at the top. They were rendered with [`scripts/svg2gif.swift`](scripts/svg2gif.swift) at the default size, one loop each at 15 fps: `svg2gif <svg> <gif> 0 <loop>` with loops of 2.4, 1.5, 2.4, 1.6, 1.2, 2.4, 1.6, 2, 1.2 and 1.6 seconds (in the order the SVGs are listed). The football is pixel art drawn in code (`MascotPlay.ballArt`).

## Sparkle

The app bundle includes [Sparkle](https://github.com/sparkle-project/Sparkle), the update framework, under the MIT license. Its full license text, with the licenses of the code it includes, ships in the app as `Contents/Resources/Sparkle-LICENSE.txt`.

## Clawd as a name and character

"Clawd" is the unofficial mascot name for Claude Code, popularized by the Anthropic developer community. This project uses the character affectionately and is not affiliated with or endorsed by Anthropic.
