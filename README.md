# Bettaquarium

A Siamese fighting fish (*Betta splendens*) in a small planted aquarium, built in Godot 4.
Everything is generated in code: the fish, its fins, colours and behaviour, the plants, the stone, the sand and the room around the tank. There are no models or textures.

![A royal blue and crimson halfmoon betta among Vallisneria and floating plant roots](docs/hero.jpg)

![The whole tank: sand with pebbles, a stone with Anubias, Cryptocoryne, Vallisneria, frogbit and driftwood](docs/tank.jpg)

## Features

- **Two views.** Close up, the fish is life-size: the camera distance follows the window size and the screen's pixel density, so the fish is always about 4 cm long on your screen. Press `V` and the camera pulls back to show the whole 40 × 25 × 25 cm tank with its sand bed, lit at an angle from above.
- **Water surface from below.** Seen from below, the surface reflects all light: it is a rippling mirror of the water beneath, rendered by a second camera mirrored in the surface.
- **Procedural fish.** The body is lofted from a hand-tuned profile of a real betta. The fins are ray-structured sheets that fork towards the edge, with scalloped or crowned margins.
- **Shader-driven swimming.** A travelling body wave runs from behind the eyes out to the fin tips. The fins ripple, billow and trail behind the body on springs, so they overshoot and swing when the fish turns or stops.
- **Behaviour.** The fish cruises, hovers and darts. Its eyes move independently and glance around. It breathes with its gill covers, and every so often it rises to gulp air at the surface, sending out a ring of ripples. Click the fish and it bolts. It swims around the stone on the sand. Now and then it flares at its own reflection in the front pane, rests on the sand or in open water (more often in the evening), yawns, and picks at the sand for crumbs.
- **Feeding.** Drop a pellet and the fish notices it, approaches, pauses to aim, then strikes with its mouth opening and chews.
- **Plants and hardscape.** Vallisneria at the back, Cryptocoryne rosettes in front, Anubias tied onto the stone, frogbit floating at the surface with long hanging roots, and a piece of driftwood. The leaves have midribs and veins and let light through; everything sways in a slight current and gives way when the fish swims through. Press `P` to see the bare tank.
- **Nerite snails.** Three zebra nerites graze their way over the sand and up and down the panes at a few centimetres a minute, wrapping their foot round the corners. They are young ones, about 8 mm, with zebra stripes fanning out from the worn tip of a domed shell. On the front pane you see the sole from below, with waves of muscle running along it and the mouth rasping algae. The betta is curious about them: now and then it swims over, looks one over closely with both eyes and nips at it, and the snail pulls in and shuts its operculum, as it does when you click one; then it comes out again slowly.
- **Stone, sand and glass.** A procedural stone with fracture faces, erosion runnels and quartz veins, real pebbles half sunk in the sand, mulm in the hollows, a meniscus and a limescale line at the waterline, condensation above it. From inside, the side panes mirror the tank the way real glass does at a flat angle.
- **Refraction at the front pane.** Seen through the glass, the water bends the light: the tank looks shallower than it is, and everything in it closer and larger, as with a real aquarium. Every vertex in the water is drawn where the bent ray through the pane shows it. Press `R` to compare.
- **The room.** By default the tank stands in a dark room in front of a wall. Press `B` and it stands in a neon-lit city apartment instead, out of focus behind it and visible through the side panes.
- **Real colour morphs and fin types.** Halfmoon, rosetail, delta, veiltail, crowntail, double tail, plakat and others, in colours such as royal blue, red dragon, mustard gas, koi, butterfly and cellophane. They are combined the way they occur in the hobby.

![Six colour and fin variants](docs/looks.jpg)

![The tank in the neon apartment, a night skyline glowing through the window behind it](docs/apartment.jpg)

## Download

Ready-made builds are on the [releases page](https://github.com/jjochum-code/bettaquarium/releases/latest). They need a graphics card with Vulkan (Windows, Linux) or Metal (Mac).

| System | File | Starting it |
| --- | --- | --- |
| Windows 10/11, 64-bit | `Bettaquarium-1.0.0-windows-x86_64.zip` | Unpack and run `Bettaquarium.exe`. If SmartScreen steps in, choose "More info", then "Run anyway". |
| macOS, Apple silicon and Intel | `Bettaquarium-1.0.0-macos.dmg` | Drag the app to Applications. On first launch macOS blocks it; allow it under System Settings → Privacy & Security → "Open Anyway". |
| Linux, 64-bit | `Bettaquarium-1.0.0-linux-x86_64.tar.gz` | Unpack and run `./Bettaquarium.x86_64`. |

The warnings appear because the builds are not signed with a paid developer certificate.

It starts in fullscreen; the title and the keys fade in over the tank and out again. `Esc` asks before quitting.

## Running from source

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
| `F11` / `Cmd+F` / `Ctrl+F` | Toggle fullscreen |
| `B` | Switch the room: plain wall, or a neon-lit city apartment the tank stands in |
| `P` | Plants and hardscape on / off |
| `R` | Refraction at the front pane on / off |
| `I` | Show the frame rate |
| `H` | Show the keys again |
| `Esc` | Quit, after a yes/no question (`Enter` or `Y` quits, `Esc` or `N` goes back) |
| Click on the fish | Startle it |
| Click on a snail | It pulls into its shell |
| Hold the mouse button in front of it | A finger on the glass: it flares at it |

## How it is built

| File | Contents |
| --- | --- |
| `main.gd` | Scene setup: environment, lights, light shafts, drifting particles, the two camera views, life-size fitting |
| `tank.gd` | The aquarium: glass that mirrors the inside where light cannot get out, backlit frosted background, sand bed, lamp, and the water as a fog volume |
| `room.gd` | The room: a wall faintly lit by the lamp and the water, or a neon-lit apartment (`shaders/apartment.gdshader`) |
| `decor.gd` | Plants and hardscape, all procedural: Vallisneria, Cryptocoryne, Anubias on the stone, floating frogbit with hanging roots, driftwood; they sway in the current and give way to the fish |
| `pebbles.gd` | Small stones in the sand |
| `snails.gd`, `snail.gd` | Nerite snails: domed shell with zebra stripes fanning out from the apex, foot and tentacles animated in the shader, crawling over sand and panes |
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

[MIT](LICENSE). The builds contain the [Godot Engine](https://godotengine.org/license), also under the MIT license.
