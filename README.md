# upgradetree

Supported games:
- **Vibez's Upgrade Tree**
- **The Uncanny Upgrade Tree**

## Universal Auto-Loader (Recommended)
Automatically detects which game you're in (`PlaceId` / `GameId`) and loads the matching script:
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/TheRealestCVDG/upgradetree/main/loader.lua"))()
```

---

## Direct Loadstrings

### Vibez's Upgrade Tree
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/TheRealestCVDG/upgradetree/main/vibez_upgrade_autobuyer.lua"))()
```

**Features:**
- **11 Upgrade Trees** with Cheapest / Most Expensive / Tree Order / Nearest policies, reserve %, remote click / auto-TP, and branch isolation
- **Optional Tab**: Independent Useless tree autobuyer for the Extra / Useless and Useless Rebirth upgrades, plus a Useless-only Buy Once button. Off by default; shares the main purchase settings.
- **Reset Layers** with separate per-layer cooldowns, countdown timer, branch upgrade-wait gates, and optional **Smart Reset ROI** multiplier gate; reset priority before purchases, live wait reasons, server-confirmed reset tracking, and Reboot thresholds matched to the milestone board
- **Studs Automation** (`StudClick`, board upgrades with priority order, `Desert` & `Cactus` trees, and separate cooldowns for `Studify`, `Cactus`, `Snowstorm`, and `Singularity`)
- **Events Tab**:
  - **1M Visits Event** (`Visits` / `Likes` / `Ccu` subtree toggles, `Update 0 -> 10`, `CCU-Ify`, `New Game Loop` with separate cooldowns)
  - **Halloween Event** (`Pumpkins` / `Zombies` / `Ghosts` subtree toggles, synced `Zombie` / `Ghost` / `HalloweenLoop` resets, and optional countdown bypass)
- **Extras Tab**: Code Redeemer (auto-scrape + custom code), Nametag Manager (`EquipNametag` + auto-equip), and anonymous **Discord Milestone Webhooks**
- **Info Tab**: Browse live milestone requirements and rewards for Singularities, Reboots, Prestiges, Dark Matter, Studify, Snowstorms, Halloween Loops, Updates, and New Game Loops, with current progress and automatic refresh.
- **Status & Live ETAs**: Real-time currency `/s` rates, reset pending gains, and live ETAs to next upgrades and reset milestones
- **Overnight AFK & Misc**: 20m Anti-AFK, Auto-Reconnect + `queue_on_teleport`, Admin Jumpscare Blocker, Silent AFK Game Settings preset, Black Screen Mode, FPS Cap, GPU Optimizer, and fixed Blackhole Atom Collector (`Button11a` or `Reboot >= 1`, auto-synced cooldown, optional visual cleanup)

### The Uncanny Upgrade Tree
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/TheRealestCVDG/upgradetree/main/upgrade_purchaser.lua"))()
```
