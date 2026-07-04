# Demiurge

A god-game about simulated reality. You author a small world and its inhabitants;
the drama is whether they can *notice they're inside a simulation* — and, soon,
whether you dare descend and become one of them with a machine for a god.

Built in **Godot 4.5**.

## Run it

1. Open Godot 4.5, import this folder (`project.godot`).
2. Press **F5** (main scene is `scenes/main.tscn`).

## Play (God mode)

A colony of 90 inhabitants roams, clusters, and stops to **talk** (linked pairs
with little speech glyphs) under a day/night sky. A calendar runs from creation
at **00.00.0000**, at a speed you control.

| | |
|---|---|
| `Space` | pause / resume |
| `[` `]` | slower / faster ( 0.5× → 1× → 2× → 5× → 10× → 25× → 50× → 100× ) |
| `D` | **descend** into the body nearest the cursor — become an inhabitant (see below) |
| `G` | **glitch** — rewind everyone 150 ticks. They remember; the world doesn't. Déjà vu. |
| `L` | **bend the law** — invert gravity for a moment. |
| `E` | **reveal the edge** — a wall closer than the world should allow. |
| click | **wipe a memory** — zero one inhabitant's suspicion (neighbours re-infect it). |
| `R` | reseed the world. |

## Descend — Incarnate mode (`D`)

Press `D` and the camera dives into one inhabitant. The edit-token passes from you
to **the machine**: a dialogue box opens and the *operator of the reality you now
live inside* speaks to you. Steer your body with the **arrow keys**, type to probe
it ("is this real?", "what's past the edge?", "what did I do yesterday?"), and it
will reassure, deflect, and sometimes **bend the world around you** — a glitch, a
reversed law, a wall. Press `Esc` (or `D`) to **surface**, and read back what the
machine did to you while you were under.

By default the operator is a built-in scripted voice — no setup needed. To let a
real model improvise it, set an OpenAI-compatible key in
`~/Library/Application Support/Godot/app_userdata/Demiurge/settings.json`
(`base_url`, `api_key`, `model`) or launch with `DEMIURGE_API_KEY=… open build/Demiurge.app`.

Inhabitants shift blue → red as they suspect, and gain a white ring when they
**wake**. Red threads are *tears* — the gap between what an inhabitant predicted
and where reality actually put it. Pull seams and watch doubt ripple outward and
spread mouth to mouth through conversations. Leave it alone and it forgets. Speed
time up and watch the date fly and the day/night wash strobe.

The point of the toy: **private noise never wakes anyone; only *shared* anomalies
do.** That invariant is the whole design.

See [`docs/DESIGN.md`](docs/DESIGN.md) for the architecture and the roadmap
(the Switch → Incarnate mode, then nested sims).
