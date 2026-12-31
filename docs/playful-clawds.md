---
aliases: [Playful Clawds, High-fives, Throwing Clawds, Compaction squeeze]
tags: [feature, animation, settings]
---

# Playful Clawds

A few bits of play on top of the session states: Clawds walk at their state's pace and show off now and then, high-five when they meet, desktop Clawds can be picked up and thrown, and a Clawd squeezes like an accordion while its conversation is compacted.

Back to [the index](README.md).

## High-fives

When two Clawds walk into each other in the same lane, and both are **idle** or **waiting for you** (`awaiting`), they stop, jump together with the happy sprite for about a second and a half, then walk off the way they came. It works on the Touch Bar and the desktop pet, subagent Clawds included.

- **Busy Clawds don't play.** One that is thinking, working, asking, sleeping or showing an error turns back instead. A high-five never hides what a session is doing.
- **Nobody walks through anybody.** Neighbours closer than arm's length (the high-five distance below) who aren't about to high-five turn back, and a sleeping Clawd that ends up on top of another (after a throw, a lane change or a hop across the Dock) steps aside until there's room. In a lane too full for everyone, they stay squeezed in. A new Clawd appears in the widest gap of its lane, not at a random spot.
- **A new state ends it at once.** If a session needs you mid high-five (a permission prompt, say), its Clawd switches straight to the new sprite. The other one finishes alone.
- **30-second cooldown.** After a high-five, a Clawd won't do another for 30 seconds, so a crowded Touch Bar doesn't turn into nonstop clapping.
- **"Meeting"** means the two are walking towards each other and their centres are within 88 sprite pixels, which is how far apart two Clawds are when their hands touch. Only neighbours in a lane can meet.

Turn it off in **Settings › Appearance › Playful Clawds** (menu bar › **Settings…**). It takes effect on the next step of the walk and is saved as `playfulClawds` (default on).

## Pace and tricks

Clawds never stop walking. How they walk depends on the state, as a multiple of each Clawd's own speed:

| State | Pace | Reads as |
|---|---|---|
| `sleeping` | 0.35× | Sleepwalking: the sprite shuffles its own feet, arms out in front |
| `error` | 0.45× | Limping off |
| `thinking` | 0.6× | Pacing while he thinks |
| `waking` | 0.8× | Still groggy |
| `awaiting` | 0.9× | Strolling while he waits for you |
| `idle`, `notification` | 1× | Strolling |
| `working` | 1.1× | Busy |
| `happy` | 1.3× | Skipping along |
| `asking` | 1.5× | Hurrying over to get your attention |

His feet step as he walks. Every sprite draws Clawd's four legs standing still, so while he walks each frame shows in two versions, one with the outer left and inner right feet lifted and one with the other pair, swapped about four times a second, in a loop with a whole, even number of steps so the trot loops with the sprite. The legs are found in the pixels, frame by frame (the bottom rows where his body is only two to four narrow columns), so this works for every sprite whose feet show: 17 of the 21. The others stay as they are: lying down (error), legs squashed too short (dozing), the skateboard, and the sleepwalker, whose sprite shuffles on its own. Sprites without stepping feet get a little bounce on every step instead, one or two screen pixels. Feet and bounce stop while he's in the air, high-fiving, dancing or held. The code is in `Sources/Clawd/WalkingLegs.swift`.

Every 15 to 40 seconds, a Clawd that is **idle** or **waiting for you** does a trick:

- **Pirouette.** He turns all the way round on the spot.
- **Big hop.** Crouch, jump, and land with a squash.
- **Zoomies.** Three times the speed for about two seconds, with faster steps to match.
- **Skateboard.** He hops on a skateboard and rolls along at 2.2 times his speed for four seconds, knees bent and arms out for balance, wheels turning. No steps: he rolls.
- **Dance.** He stops for about three seconds of disco: pointing up and down, swinging his hips, music notes floating up.
- **Football.** He brings out a ball (see below).

Any new session state ends a skateboard ride, a dance or a celebration at once, as it ends a high-five, so you always see what a session is doing.

Tricks are play, so **Playful Clawds** turns them off with the high-fives, and puts away a ball that's out. The pace and the bounce stay.

### Football

A Clawd doing the football trick puts a pixel-art ball down in front of him. For 25 seconds, every Clawd in that lane that is idle or waiting for you runs after the ball and kicks it when he reaches it, with a little hop. Busy Clawds walk on as usual, and one game is on at a time.

- **The ball** rolls along the lane, slowing down with friction, and bounces off its ends. Kicks go away from the kicker, some low and long, some lofted. It turns a quarter at a time as it rolls, so the pixel art stays crisp.
- **A goal** is the ball hitting the end of the lane hard (at least 2.5 GIF pixels per tick). Whoever kicked it last celebrates with the confetti sprite for a second and a half.
- **Full time:** after 25 seconds the ball fades away.

A lone Clawd plays too: he dribbles the ball up and down the lane by himself.

## Throwing desktop Clawds

On the [desktop pet](desktop-pet.md), press on a Clawd and drag:

1. **Pick up.** Once the pointer moves 4 points, Clawd is lifted and flails (the startled "!" sprite) under the pointer. A press that doesn't move is still a click and jumps to the session.
2. **Throw.** Let go while moving and Clawd flies off at the speed of the last ~80 ms of the drag, capped at 3,200 points per second. Stop before letting go and he just drops.
3. **Bounce.** Gravity pulls him down. He bounces off the bottom of the window, the screen's sides and the top, losing more than half his speed each time. He comes to rest once a bounce is too weak to lift him.
4. **Land.** A quick squash on touchdown, then the session's current sprite again. If he landed outside the area he walks in (on the Dock, with **Beside the Dock**), he walks back to the nearest strip. Sleeping Clawds walk back too.

You can catch a Clawd in mid-air. The session's state keeps updating while he's held or flying and shows as soon as he lands.

**How the window copes.** The pet's window is normally one Clawd tall at the bottom of the screen. While a Clawd is held or flying, it grows to the top of the screen (under the menu bar) and shrinks back once everyone has landed. Clicks still only land on Clawds: the window takes the mouse only while the pointer is over one, as it always does, and keeps it from the press until you let go.

The Touch Bar has no drag. Its Clawds can't be thrown.

## The compaction squeeze

While Claude Code compacts a conversation (`PreCompact`), its Clawd shows the sweeping sprite and squeezes down like an accordion, about once every 1.4 seconds. When compaction finishes (`PostCompact`), he springs back up with one big boing and the happy jump. Before, the sweeping sprite was the only cue, and it also shows up in the ordinary working rotation, so you couldn't tell compaction apart.

## How it works

- `MascotPlay` (`Sources/Clawd/MascotPlay.swift`) holds the rules without views, so tests can drive them: who meets whom, one physics step of a flight, throw speed from pointer samples, which lane a landing Clawd joins, and the squash-and-stretch animations.
- `MascotTroupe` gives each mascot an `activity` (none, high-five, held, flying, riding, dancing, celebrating) next to its session state. Skateboarding, dancing and celebrating show sprites from `Resources/sprites/play/` (and the confetti one from `happy/`) through `SpriteAnimator.set(sprite:)`, whatever the state. The football game (`MascotTroupe.Game`) is a ball view under the Clawds; its physics, kicks and art are in `MascotPlay`. The walk tick moves walkers, steps flights, ends high-fives that are over and starts new ones. The session state is always stored. Only the sprite waits until the activity ends.
- The squeeze, pop and landing, the pirouette and the hop are Core Animation keyframe animations of the mascot view's `transform`, scaled around Clawd's feet so he stays standing where he is. The step bounce is an additive animation of `transform.translation.y`, so it rides on top of everything else. The render server runs them, as it does the GIF frames.
- `DesktopPetController` tells a click from a drag, keeps the last few pointer positions for the throw, and grows or shrinks the window.
