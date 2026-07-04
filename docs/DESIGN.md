# Demiurge — Design

*A god-game about brains in vats. You author a world; its inhabitants try to
notice they're inside one — and at any moment you can descend and become one of
them, with a machine as your god.*

## The one idea

God, inhabitant, and nested-sim are the **same object** at different privilege
levels: an *observer with a belief state and a set of edit rights*. Who holds
the **edit token** (`Operator`) is the only thing that changes between modes.

- **God mode** — the player holds the token. You pull seams; the drama is whether
  the colony figures out it's simulated. *(implemented)*
- **Incarnate mode** — you Descend into one agent; the token passes to an LLM,
  which runs the anomalies against *you*. *(step 4)*
- **The engine** — sims nest, each with a compute budget and a P(base) meter.
  *(step 5)*

## Why the physics is built the way it is

Two non-negotiable properties, and every constant defends them:

- **Reproducible** — seeded RNG + fixed timestep. Same seed → same world. Needed
  for rewind and for the déjà-vu glitch.
- **Riggable** — anomalies are injected *on top* of the physics as explicit
  events. That is what "pulling a seam" is.

## The two systems that carry the game

**1. Agent epistemics** (`agent.gd`, `world_engine.gd::_update_minds`).
Each agent runs dead-reckoning: "I'll keep drifting straight." Reality moves it;
the gap is **surprise**. The keystone rule: only surprise the colony *shares*
becomes **suspicion** — a spike in mean surprise above the learned baseline,
weighted by the agent's own shock. A private hiccup is noise; a shared anomaly
is evidence. Suspicion is also **contagious** between neighbours, so waking
spreads spatially. Cross `WAKE` → the agent latches awake.

**2. Seams** — the creator's levers, each an anomaly the colony may or may not catch:

| Seam | Key | Mechanic | Why it's detectable |
|---|---|---|---|
| Glitch / déjà vu | `G` | rewind bodies 150 ticks, leave minds intact | memory disagrees with the world → huge correlated surprise |
| Bend the law | `L` | invert & amplify gravity for ~45 ticks | sustained correlated surprise; the more physics you break, the faster they wake |
| Reveal the edge | `E` | hard wall closer than the physics implies | agents that reach it collide with nothing → surprise |
| Edit memory | click | wipe one agent's suspicion | neighbours still remember; contagion re-infects |
| Reseed | `R` | new deterministic world | — |

## Architecture

```
Operator     (autoload)  who holds the edit token; the reality-edit log
WorldEngine  (autoload)  deterministic tick loop, physics, epistemics, seams, rewind history
GodView      (main.tscn) render colony by doubt, draw the tears, seam hotkeys
```

## Roadmap

1. ✅ Substrate + deterministic tick + rewind history.
2. ✅ Agents with shared-surprise epistemics + contagion.
3. ✅ Seams + God-mode HUD. **← playable now.**
4. ✅ **The Switch (Descend).** `D` → `Operator.holder = MACHINE`; camera dives &
   zooms onto the body, arrow keys steer it, a dialogue box opens. An LLM
   (`llm_client.gd`, config in `Settings`) plays the operator, fed world-state
   each turn; it replies + emits `ACT: none|glitch|bend|edge`, which fires the
   real seam. No key → a scripted operator (`incarnate_ui._scripted`). Ascend
   (`Esc`/`D`) replays `Operator.edit_log` — what was done to you while under.
5. ⏳ **Nesting.** An agent spawns a child world with a fraction of the parent's
   compute budget; a real P(base reality) meter falls out of the layer stack.

Also added since step 3: boids social motion + conversations (gossip spreads
doubt), a world calendar from `00.00.0000` with pausable fractional-to-100×
playback, and a day/night wash.

## Tuning notes

Constants live at the top of `world_engine.gd`. To make the colony harder to
wake: lower `K_GAIN` / raise `SUSPICION_DECAY` toward 1.0. To make doubt spread
faster: raise `K_CONTAGION` / `CONTAGION_R`. `NOISE` is private jitter and must
stay *uncorrelated* — raising it should NOT wake anyone, which is the invariant
that proves the epistemics work.
