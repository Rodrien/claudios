---
aliases: [Desktop pet, Dock pet, Desktop Clawds]
tags: [feature, desktop, dock, settings]
---

# Desktop pet

The desktop pet puts the Touch Bar's Clawds on the screen: they walk along the bottom of the screen, next to the Dock. It works on any Mac, with or without a Touch Bar, and runs alongside the Touch Bar stage if you have one.

Back to [the index](README.md).

## Turning it on

Open the Claudios menu in the menu bar, choose **Settings…**, and go to the **Desktop Pet** tab. Pick a **Placement**:

| Choice | What you get |
|---|---|
| **Off** | No Clawds on the desktop. The default. |
| **Along the Dock** | Clawds walk the full width of the screen, standing on top of the Dock. If the Dock autohides or sits on the left or right, they walk on the bottom edge of the screen instead. |
| **Beside the Dock** | Clawds stay in the empty strips left and right of a bottom Dock, so they never cover its icons. They spread over both strips, and a Clawd reaching the Dock hops across to the other strip when it has fewer Clawds, as if it walked behind the Dock, so even a single Clawd uses both sides. If the Dock autohides or sits on a side, there is nothing to stand beside, so they walk the whole bottom edge. If the Dock is so wide that no strip fits a Clawd, they stand on top of it, as in Along the Dock. |

The choice takes effect immediately and is saved in Claudios's preferences (`defaults read io.github.rodrien.claudios desktopPet`: `off`, `alongDock` or `besideDock`). It is separate from the **Touch Bar** and **Menu bar** checkboxes in **Settings › General**, so a Touch Bar Mac can show Clawds in both places.

### Side

With Beside the Dock, **Side** picks which strip Clawds may use. It's disabled for the other placements.

| Side | What you get |
|---|---|
| **Both Sides** (default) | Clawds spread over both strips and hop between them, as described above. |
| **Left Side** | Everyone stays left of the Dock. |
| **Right Side** | Everyone stays right of the Dock. |

Switching sides moves every Clawd over straight away. When there is no strip to stand in (the Dock autohides, sits on a side, or is too wide), a single side means that half of the screen: Clawds walk from the screen's edge to its middle, on the bottom edge or on top of a wide Dock. You can still throw a Clawd to the other side; he walks back. It's saved as `desktopPetSide` (`both`, `left` or `right`).

### Size

The same tab has a **Size** menu (disabled while the placement is Off):

| Size | Points per sprite pixel | Clawd's height |
|---|---|---|
| Extra Small | 0.25 (the Touch Bar's size) | ~15 pt |
| Small | 0.375 | ~23 pt |
| **Medium** (default) | 0.5 | ~30 pt |
| Large | 0.75 | ~45 pt |
| Extra Large | 1.0 | ~60 pt |

Walking speed and the clickable area scale with the size, so a small Clawd strolls rather than sprints. Changing the size redraws the pet straight away. It's saved as `desktopPetSize` (`extraSmall` … `extraLarge`).

## What you see

The same Clawds as on the Touch Bar: one per live Claude Code session, a smaller one per running subagent in its parent's colour, and the same sprites for each state. At the default size Clawd is drawn at half a point per sprite pixel, about 30 points tall: on a Retina display that's exactly one screen pixel per sprite pixel. Sizes that enlarge the art use nearest-neighbour scaling, so the pixels stay square. Sizes that shrink it (Extra Small and Small on Retina, and every size up to Medium on a non-Retina display) use smooth scaling instead, because nearest-neighbour would drop whole rows of pixels.

When no session is live, a single sleeping Clawd stays on the desktop, as on the Touch Bar. That way you can tell the pet is on. Everyone walks back and forth, all the time, each at their state's pace, feet stepping (see [Playful Clawds](playful-clawds.md#pace-and-tricks)). Sleeping Clawds sleepwalk, very slowly, arms out in front. They keep their distance: a Clawd turns back rather than walk through another (unless the two stop for a [high-five](playful-clawds.md)), and a new Clawd appears in the widest gap.

**Demo Mode** (in Settings) cycles every Clawd through all states, on the desktop too.

## What a session has spent

Rest the pointer on a Clawd for a moment and a card shows over him:

```text
claudios  ·  Opus 5.5
$12.89  ·  29.3M tokens  ·  2 subagents
in 294  ·  out 176K  ·  cache 28.4M read, 739K written
Estimated at Anthropic API list prices
```

- **Title:** the session's project folder and the models that answered. A subagent Clawd shows "Subagent of …" and only that subagent's own use.
- **Cost and tokens:** everything the session has used so far, its subagents included (counted on the right).
- **Breakdown:** fresh input, output, and prompt-cache reads and writes. Long sessions are mostly cache reads, which cost a fraction of fresh input.

The card follows the Clawd while he walks, updates every 3 seconds, and goes away when the pointer leaves. Clicking still jumps to the session.

**Where the numbers come from.** Every hook event names the session's transcript (`transcript_path`), and Claude Code writes the token usage of every API response into it; subagents get their own transcript under `<session>/subagents/`. Claudios reads those files on your Mac, only the lines added since the last look, and counts each response once (Claude Code writes one line per content block, all with the same usage). Nothing is sent anywhere.

**The cost is an estimate** at Anthropic's API list prices for each model (`ModelPricing` in `Sources/Clawd/SessionUsage.swift`): input, output, cache writes at 1.25× input (5-minute) or 2× (1-hour), and each model's cache-read price; fast mode counts double. It isn't your bill: Claude on Vertex AI or Amazon Bedrock is priced by Google or Amazon, and a Claude subscription isn't billed per token at all. A model missing from the table is priced by family at its most expensive recent price, and the amount shows with a "≈".

A session's card shows once Claudios has seen one of its events since launch (that's how it learns where the transcript is). The Touch Bar has no hover, so it has no card.

## Clicking a Clawd

Click a Clawd to jump to its session's terminal. It's the same as tapping it on the Touch Bar, so it lands in the same place (see [Tap to jump](tap-to-jump.md)). A subagent Clawd jumps to its parent session.

Drag a Clawd instead and you pick it up; let go to throw it. A click only counts as a drag once the pointer moves 4 points, so ordinary clicks still jump. See [Playful Clawds](playful-clawds.md#throwing-desktop-clawds).

Clicks anywhere else go through to whatever is underneath, so the pet never gets in the way of the windows behind it. How that works: the pet's window ignores the mouse by default. About 30 times a second, Clawd checks whether the cursor is over one of them, and only then lets the window take the click. The clickable area is the Clawd's body (about 36 × 32 points at Medium, scaling with the size) from the ground up, not the props around him such as thought bubbles. Clicking a Clawd doesn't take focus away from the app you're in.

Clicking an empty part of the desktop never jumps anywhere, unlike tapping empty Touch Bar space.

## How Claudios finds the Dock

Claudios needs no Accessibility or Screen Recording permission for this. It works out:

- **Which edge and how thick.** macOS reports each screen's full frame and its "visible frame", the part not covered by the menu bar or the Dock. A visible Dock leaves a strip along its edge, and the strip's width is the Dock's thickness. Clawds in Along the Dock stand on top of that strip.
- **Autohide and orientation.** Read from the Dock's own preferences (`com.apple.dock`: `autohide`, `orientation`). An autohiding Dock reserves almost nothing, so Clawds stand on the screen's bottom edge, and the Dock slides up over them when you call it.
- **How wide (Beside the Dock only).** No permission-free API tells an app how wide the Dock is. The Dock reports itself as one window covering the whole screen, and the Accessibility API, which does know, needs you to grant access. So Clawd estimates it from the Dock's preferences: icon size (`tilesize`), the number of pinned apps and folders, recent apps (if **Show suggested and recent apps** is on), running apps that aren't pinned, Finder and Trash, separators, and magnification. The Dock is always centred, so Clawds walk from the screen edge to a little short of where the Dock should start.

The estimate errs on the wide side, so Clawds leave a gap rather than stand on an icon. It can still be off:

- Minimised windows each add a tile to the Dock that Claudios doesn't count, so a few of them can make the Dock wider than estimated.
- Apps that show a Dock icon only some of the time can be counted when they're hidden, or the other way round.
- Magnification is counted as growth at both ends at once, which makes the strips smaller than they need to be.

### When Claudios re-measures

Claudios re-measures the Dock when screens are added, removed or rearranged, when the Dock changes the visible frame (resized, moved, autohide toggled), when you switch Spaces, wake the Mac, or an app launches or quits. Dock preference changes don't always announce themselves, so while the pet is on it also re-measures every 3 seconds. That check is cheap, and it only moves Clawds when something actually changed.

## Multiple displays

Clawds go on the display that has the Dock. Claudios finds it by looking for the display whose visible frame has a Dock strip. If none has one (the Dock autohides, or a full-screen app has it hidden), they go on the main display, the one with the menu bar. When the Dock moves to another display, the Clawds follow within a few seconds.

## Full-screen apps

Clawds hide while an app is full screen on their display and come back when you leave it. The pet's window simply isn't allowed into full-screen Spaces, so nothing has to watch for full screen.

## The window

For the curious: the pet is a borderless, transparent window one Clawd-height tall across the whole bottom of the screen.

- It's on every Space and stays put in Mission Control. It doesn't show up in ⌘-Tab, the Window menu or window cycling, and it never becomes the active window.
- It sits just below the Dock's level: above every app window and floating palette, but under the Dock. Magnified Dock icons and an autohiding Dock sliding in draw over Clawds, not under them.
- It's off completely when the setting is **Off**: no window, no timers, no observers.

## Energy use

Clawds always walk, so their positions update about 30 times a second, and each Clawd's GIF animates at its own frame rate. The step bounce and tricks are Core Animation animations, run by the render server, not the app. With the setting off, nothing runs at all.

## Troubleshooting

| Problem | What to try |
|---|---|
| No Clawds on the desktop | Check **Settings › Desktop Pet › Placement** isn't **Off**. If an app is full screen on the Dock's display, Clawds are hidden until you leave full screen. |
| Clawds are on the wrong display | They follow the Dock. Move the Dock (move the pointer to the bottom of the display you want and wait), or turn off autohide so Claudios can see which display has it. |
| Clawds walk over the ends of the Dock in Beside the Dock | The width estimate is short, most likely because of minimised windows. Use Along the Dock, or set minimised windows to go into their app's icon (**System Settings › Desktop & Dock › Minimise windows into application icon**). |
| The strips beside the Dock look narrower than they need to be | Expected with magnification on, or with many running apps. The estimate errs wide on purpose. |
| Clawds float above the bottom of the screen | In Along the Dock they stand on top of a visible Dock, even when a full-screen app hides it on another Space. In Beside the Dock they stand on the screen edge. |
| A click on a Clawd went to the window behind | Clicks are passed to Clawds only once the cursor has been over one for a moment (up to 1/30 s). Click again. |
| I clicked next to a Clawd and nothing happened | If a Clawd walks away between the check and your click, that one click is swallowed; the next goes through. |

To see what Claudios decided, run it from Terminal (`/Applications/Claudios.app/Contents/MacOS/Claudios`) and look for lines like:

```
claudios: desktop pet: besideDock (both) on screen 0, dock bottom thickness 64 span 131-1308, lanes ["8-115", "1324-1432"]
```

`span` is the estimated Dock extent in screen points and `lanes` are the strips Clawds walk in.
