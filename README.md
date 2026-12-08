# Bettaquarium

A Siamese fighting fish (*Betta splendens*) in a small aquarium in a dark room, built in Godot 4.
Everything — the fish, its fins, its colours and the way it moves — is generated in code. There are no models or textures.

![A royal blue and crimson halfmoon betta](docs/hero.png)

## Features

- **Two views.** Close up, the fish is life-size: the camera distance follows the window size and the screen's pixel density, so the fish is always about 4 cm long on your screen. Press `V` and the camera pulls back to show the whole 40 × 25 × 25 cm tank with its sand bed, lit at an angle from above.
- **Water surface from below.** Seen from below, the surface reflects all light: it is a rippling mirror of the water beneath, rendered by a second camera mirrored in the surface.
- **Procedural fish.** The body is lofted from a hand-tuned profile of a real betta. The fins are ray-structured sheets that fork towards the edge, with scalloped or crowned margins.
- **Shader-driven swimming.** A travelling body wave runs from behind the eyes out to the fin tips. The fins ripple, billow and trail behind the body on springs, so they overshoot and swing when the fish turns or stops.
- **Behaviour.** The fish cruises, hovers and darts. Its eyes move independently and glance around. It breathes with its gill covers, and every so often it rises to gulp air at the surface, sending out a ring of ripples. Click the fish and it bolts. It swims around the stone on the sand. Now and then it flares at its own reflection in the front pane, rests on the sand or in open water (more often in the evening), yawns, and picks at the sand for crumbs.
- **Feeding.** Drop a pellet and the fish notices it, approaches, pauses to aim, then strikes with its mouth opening and chews.
- **Real colour morphs and fin types.** Halfmoon, rosetail, delta, veiltail, crowntail, double tail, plakat and others, in colours such as royal blue, red dragon, mustard gas, koi, butterfly and cellophane. They are combined the way they occur in the hobby.

![Six colour and fin variants](docs/looks.png)

## Running it

You need [Godot 4.4 or newer](https://godotengine.org/download) (developed on 4.7 with the Forward+ renderer).

```bash
godot --path /path/to/bettaquarium
```

Or open `project.godot` in the Godot editor and press F5.

| Key | Action |
| --- | --- |
| `V` | Switch between close-up and whole tank |
| `F` | Drop food |
| `C` | Cycle the preset palettes |
| `2` | Random colour morph and fin type |
| `Cmd+F` / `F11` | Toggle fullscreen |
| `B` | Switch the room: plain wall, or a neon-lit city apartment the tank stands in |
| `P` | Plants and hardscape on / off |
| `I` | Show the frame rate |
| `H` | Show the keys again (they are shown at start, then fade) |
| `Esc` | Quit |
| Click on the fish | Startle it |
| Hold the mouse button in front of it | A finger on the glass: it flares at it |

## How it is built

| File | Contents |
| --- | --- |
| `main.gd` | Scene setup: environment, lights, light shafts, drifting particles, the two camera views, life-size fitting |
| `tank.gd` | The aquarium: glass that mirrors the inside where light cannot get out, backlit frosted background, sand bed, lamp, and the water as a fog volume |
| `room.gd` | The room: a wall faintly lit by the lamp and the water, or a neon-lit apartment (`shaders/apartment.gdshader`) |
| `decor.gd` | Plants and hardscape, all procedural: Vallisneria, Cryptocoryne, Anubias on the stone, floating frogbit with hanging roots, driftwood; they sway in the current and give way to the fish |
| `pebbles.gd` | Small stones in the sand |
| `rock.gd` | Procedural stone: an ellipsoid cut into fracture faces, with noise, crevices and quartz veins |
| `bubbles.gd` | Bubbles of spent air rising from the gills |
| `water_surface.gd` | Water surface seen from below: mirror camera and ripples |
| `betta.gd` | Behaviour state machine, steering, feeding, eyes, mouth and gills; drives the shader |
| `betta_mesh.gd` | Procedural body and fin mesh, shaped by a fin-type dictionary |
| `betta_morphs.gd` | Preset palettes, colour morphs and fin types |
| `food.gd` | Food pellet: drops in, floats, sinks, gets eaten |
| `shaders/betta.gdshader` | Body and fin deformation (vertex), scales, fin rays and colour patterns (fragment) |
| `shaders/eye.gdshader` | Eye with a refracting cornea and its own lighting |
| `tools/` | Headless test scenes for feeding and for tracking down flickering pixels |

All motion of the fish happens in the vertex shader. The script only sets a handful of parameters per frame: swim phase and amplitude, body bend, fin drag, mouth and gill opening.

## License

[MIT](LICENSE)
