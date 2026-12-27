# NS Optimizer

A complete, lightweight, and user-friendly **Client & Server Performance Optimizer** for **Garry's Mod**, created by **NyxShadow**.

Designed with a modern UI and built-in multi-language support, **NS Optimizer** boosts client FPS through smart entity culling and graphics tweaks while keeping server tickrates stable by managing physics props automatically.

---

## Features

### Client-Side Optimization
* **Graphics & Rendering Tweaks:** Toggle shadows, 3D skybox, post-processing effects, detail props (grass), decals/debris, and texture quality.
* **Custom Display Distances:** Adjust render distances for **Player Names** and **3D2D Screens** via sliders.
* **Multicore Rendering:** One-click toggle for Garry's Mod multicore rendering with a built-in crash risk indicator.

### Admin & Server-Side Optimization
* **Smart Prop Culling:** Hide props outside the player's field of view (FOV), behind walls, or beyond a custom fade distance/zone.
* **Customizable Optimization Levels:** Fine-tune optimization intensity, target specific prop types (`prop_physics`, `prop_physics_multiplayer`, `prop_dynamic`), and configure per-gamemode presets (`Sandbox`, `DarkRP`, `TTT`, `Prop Hunt`, `Murder`, or `All`).
* **Test Mode & Counter:** Visualize hidden props with bounding boxes and monitor active optimizations in real time.
* **Physics & Anti-Lag Management:**
  * Automatically freeze physics props when released with the Physgun.
  * Disable prop collisions while held with the Physgun to prevent prop-pushing and physics lag.
  * Auto-freeze all physics props on a configurable timer or manually with a single click.
  * Automatically clean up props belonging to disconnected players after a set delay.
* **Real-Time Server Diagnostics:** Monitor live server **Tickrate**, total **Entities**, **Active Physics Objects**, **Player Count**, **Average Ping**, **Average FPS**, and a leaderboard of players with the most spawned props.

### Multi-Language Support (24 Languages)
Built-in localization supporting **24 languages** directly from the menu:
English, Français, Deutsch, Español, Italiano, Português, Русский, Українська, Polski, Nederlands, Svenska, Dansk, Norsk, Suomi, Čeština, Română, Magyar, Ελληνικά, Türkçe, Tiếng Việt, Indonesia, 中文, 日本語, 한국어.

---

## Installation

1. Click the green **Code** button at the top of this repository and select **Download ZIP**.
2. Extract the downloaded archive.
3. Rename the folder to `ns-optimizer` (make sure the `lua` folder is directly inside it).
4. Place the folder into your `garrysmod/addons/` directory.
5. Restart your game or server.

---

## Usage & Commands

* **Open Menu:** Type `[ns_menuoptimizer]` in the console.
* **Client Tab:** Available to players to customize their personal FPS and rendering settings.
* **Admin Tab:** Restricted to administrators to configure server-wide culling, physics rules, diagnostics, and language settings.

---

## License & Terms of Use

Copyright (c) 2026 **NyxShadow**. All rights reserved.

* **Free to Use & Edit:** You are allowed to download, use, and modify this addon for personal use or on your Garry's Mod server free of charge.
* **Mandatory Credit:** You must clearly credit **NyxShadow** and link back to this official GitHub repository.
* **No Resale or Monetization:** Selling, renting, or monetizing this addon or any modified version of it is strictly prohibited.
* **No Republishing:** Re-uploading or redistributing this addon (on the Steam Workshop, GitHub, or any other website) without prior written permission is strictly forbidden.

See the [LICENSE](LICENSE.md) file for full details.
