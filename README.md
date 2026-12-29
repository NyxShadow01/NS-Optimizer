# NS Optimizer

**English** | [Français](README_FR.md)

A lightweight, user-friendly **performance optimizer** for **Garry's Mod**, created by **NyxShadow**.

**NS Optimizer** aims to improve client FPS through smart prop culling and graphics settings, and helps reduce server load by managing physics props. Results depend on the map, the number of props, the installed addons and the player's hardware.

---

## Features

### Smart Prop Culling (client-side rendering, configured by admins)
* Stops drawing props that are outside the field of view, behind map walls, or too far away (size-based fade distance). Props are not deleted.
* 5 optimization levels.
* Supported by default: `prop_physics`, `prop_physics_multiplayer`, `prop_dynamic`, `prop_dynamic_override`, `prop_sphere`, and `prop_ragdoll` (disabled by default, may cause bugs).
* Superadmins can add other entity classes, with a warning for risky ones.
* Can run on one chosen gamemode (`Sandbox`, `DarkRP`, `TTT`, `Prop Hunt`, `Murder`) or on all of them.

> `prop_static` and `prop_detail` are compiled into the map and **cannot** be culled.

### Player Settings
* Toggle shadows, 3D skybox, post-processing effects, detail props (grass), and decals/debris.
* Set display distances for **player names** and supported **3D2D screens**.
* Multicore rendering toggle, with an **estimated** crash risk indicator.

Some options depend on what Garry's Mod and the map allow. Baked map shadows cannot be removed.

### Physics & Server Tools
* Freeze physics props when released with the Physgun.
* Disable collisions while a prop is held with the Physgun.
* Freeze all physics props and ragdolls (map props included), on a timer or with one click.
* Remove props, ragdolls and effects left by disconnected players, on a timer or with one click. Only items spawned through the spawn menu after installation are tracked.

### Diagnostics
Server tickrate, entity count, active physics objects, player count, average ping and FPS, and the players with the most props.

### Test Mode
* `testoptimizer 1`: shows the live culling field of view and outlines the props still rendered.
* `testoptimizer 2`: freezes the view, shows a 3D wireframe figure at its origin, and lets you rotate it with the numpad (`4`, `6`, `8`, `2`).
* `testoptimizer 0`: turns test mode off.

### Languages
24 languages selectable in the menu: English, Français, Deutsch, Español, Italiano, Português, Русский, Українська, Polski, Nederlands, Svenska, Dansk, Norsk, Suomi, Čeština, Română, Magyar, Ελληνικά, Türkçe, Tiếng Việt, Indonesia, 中文, 日本語, 한국어.

The most recent menu texts are only translated into English and French; other languages fall back to English for them.

---

## Installation

1. Click the green **Code** button at the top of this repository, then **Download ZIP**.
2. Extract the archive.
3. Rename the folder to `ns-optimizer` (the `lua` folder must be directly inside it).
4. Move it into `garrysmod/addons/`.
5. Restart your game or server.

---

## Commands

| Command | Description |
|---|---|
| `ns_menuoptimizer` | Opens the menu |
| `optimizer 0/1` | Disables / enables culling (if players are allowed to) |
| `optimizer_debug 0/1` | Shows the hidden props counter |
| `testoptimizer 0/1/2` | Test mode |

* **Client view:** available to every player for personal settings.
* **Admin view:** restricted to the groups in `MenuGroups` (`superadmin` by default).
* `testoptimizer` and `optimizer_debug` are restricted to `TestGroups` (`superadmin` and `admin` by default).

Command names, groups and default values can be changed in `lua/cl_configs.lua`. Settings saved from the menu are stored in `garrysmod/data/optimizer_config.json` and take priority over that file.

---

## License & Terms of Use

Copyright (c) 2026 **NyxShadow**. All rights reserved.

* **Free to use and edit:** you may download, use and modify this addon, for personal use or on your Garry's Mod server, free of charge.
* **Mandatory credit:** you must clearly credit **NyxShadow** and link back to this official GitHub repository.
* **No resale or monetization:** selling, renting or monetizing this addon, or any modified version of it, is strictly prohibited.
* **No republishing:** re-uploading or redistributing this addon (Steam Workshop, GitHub or any other website) without prior written permission is strictly forbidden.

See the [LICENSE](LICENSE.md) file for full details.
