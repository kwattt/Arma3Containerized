# ARMA 3 Dedicated Server — Docker + SteamCMD

A production-ready ARMA 3 dedicated server running in Docker, using the official **SteamCMD** for installation and mod management.

## Features

- **SteamCMD-based** — uses Valve's official command-line client (no fragile Python Steam libraries)
- **Auto-update** — server binaries update on every container restart
- **Workshop mods** — specify Steam Workshop IDs and they're downloaded automatically
- **Creator DLC** — support for all 7 CDLCs (CSLA, GM, SOG:PF, WS, Spearhead 1944, Reaction Forces, Expeditionary Forces)
- **Headless clients** — spawn configurable headless client processes
- **Key management** — `.bikey` files are collected from all mod sources automatically
- **Local mods** — drop mod folders into `./mods` or `./servermods`
- **Persistent volumes** — server files and Steam workshop cache persist across rebuilds
- **Graceful shutdown** — traps `SIGINT`/`SIGTERM` for clean exit

## Quick Start

```bash
# 1. Clone this repo
git clone <repo-url> arma3server && cd arma3server

# 2. Create directories and your .env
mkdir -p server configs/profiles steamapps mods servermods
cp .env.example .env
# Edit .env with your Steam credentials (Steam Guard must be disabled)

# 3. Build & start
docker compose up -d

# 4. View logs
docker compose logs -f

# 5. Stop
docker compose down
```

On first run, SteamCMD will download ~10-15 GB of server files. Subsequent starts only update changed files.

## Directory Structure

```
arma3server/
├── Dockerfile              # Container definition
├── entrypoint.sh           # Startup script (SteamCMD + launch logic)
├── docker-compose.yml      # Compose stack
├── .env.example            # Environment variable template
├── .env                    # Your credentials (git-ignored!)
├── configs/
│   ├── main.cfg            # Server configuration
│   └── profiles/           # Server profiles, RPT logs, difficulty settings
├── server/                 # Game files (steamcmd), mpmissions/, savegames
├── steamapps/              # Steam workshop download cache
├── mods/                   # Client-side mods (place folders here)
└── servermods/             # Server-side only mods
```

**Where data lives at runtime:**
| What | Path on host | Inside container |
|---|---|---|
| Server binary / game data | `./server/` | `/arma3/server/` |
| Missions (.pbo) | `./server/mpmissions/` | `/arma3/server/mpmissions/` |
| Savegames | `./server/mpmissions/<mission>.<map>/` | same |
| Server profiles, RPT logs | `./configs/profiles/` | `/arma3/configs/profiles/` |
| Workshop mod cache | `./steamapps/` | `/arma3/steamapps/` |
| Local mods | `./mods/`, `./servermods/` | `/arma3/mods/`, `/arma3/servermods/` |

## Environment Variables

### Required

| Variable | Description |
|---|---|
| `STEAM_USER` | Steam account username (does not need to own Arma 3, Steam Guard must be **off**) |
| `STEAM_PASSWORD` | Steam account password |

### Steam

| Variable | Default | Description |
|---|---|---|
| `STEAM_BRANCH` | `public` | Steam branch: `public`, `profiling`, `creatordlc`, `prerelease`, etc. |
| `STEAM_BRANCH_PASSWORD` | *(empty)* | Password for locked branches |
| `STEAM_VALIDATE` | *(empty)* | Set to `true` to validate all files on update |
| `SKIP_INSTALL` | `false` | Set to `true` to skip SteamCMD entirely on startup |

### Server

| Variable | Default | Description |
|---|---|---|
| `ARMA_BINARY` | `./arma3server_x64` | Server executable |
| `ARMA_CONFIG` | `main.cfg` | Config file in `/arma3/configs` |
| `ARMA_PROFILE` | `server` | Profile name |
| `ARMA_WORLD` | `empty` | World to load on startup |
| `ARMA_LIMITFPS` | `1000` | Server FPS cap |
| `ARMA_PARAMS` | *(empty)* | Extra Arma CLI arguments |
| `PORT` | `2302` | Game port (also uses PORT+1 through PORT+4) |

### Headless Clients

| Variable | Default | Description |
|---|---|---|
| `HEADLESS_CLIENTS` | `0` | Number of headless client processes |
| `HEADLESS_CLIENTS_PROFILE` | `$profile-hc-$i` | Naming template (`$i` = index, `$profile` = profile name) |

### Mods

| Variable | Default | Description |
|---|---|---|
| `MODS_LOCAL` | `true` | Load mods from `./mods` directory |
| `MODS_WORKSHOP_IDS` | *(empty)* | Space-separated Steam Workshop IDs |
| `MODS_PRESET` | *(empty)* | Arma 3 Launcher preset (.html file or URL) |
| `CLEAR_KEYS` | `true` | Clear keys on each start (keys are re-synced from mods) |

### Creator DLC

| Variable | Default | Description |
|---|---|---|
| `ARMA_CDLC` | *(empty)* | Semicolon-separated CDLC flags: `csla;gm;vn;ws;spe;rf;ef` |

## Using Workshop Mods

### Manual IDs

Set `MODS_WORKSHOP_IDS` in your `.env` with space-separated Steam Workshop IDs:

```env
MODS_WORKSHOP_IDS="450814997 463939057 1779063631"
```

Common workshop IDs:
- **CBA_A3**: `450814997`
- **ACE3**: `463939057`
- **TFAR**: `894678801`
- **ACRE2**: `751965892`

The server will download and symlink them on every start. The Steam workshop cache (`./steamapps/`) is a bind mount, so downloads persist.

### Arma 3 Launcher Preset

You can export your mod list from the Arma 3 Launcher as an HTML file and point `MODS_PRESET` at it:

```env
# Local file (place it at the project root)
MODS_PRESET="my_mods.html"

# Or a URL (e.g., your unit hosts a shared preset)
MODS_PRESET="https://example.com/unit_preset.html"
```

The entrypoint parses the HTML, extracts all workshop IDs, and downloads them with SteamCMD. You can combine `MODS_PRESET` with `MODS_WORKSHOP_IDS` — they're merged and deduplicated automatically.

## Using Local Mods

1. Place your mod folder into `./mods/` or `./servermods/`
2. Ensure the mod folder and its `addons/` subdirectory are **lowercase**
3. Keys (`.bikey` files) are automatically collected

## Creator DLC

```env
# Load multiple CDLCs
ARMA_CDLC="gm;vn;ws"
```

| Flag | DLC |
|---|---|
| `csla` | CSLA Iron Curtain |
| `gm` | Global Mobilization |
| `vn` | S.O.G. Prairie Fire |
| `ws` | Western Sahara |
| `spe` | Spearhead 1944 |
| `rf` | Reaction Forces |
| `ef` | Expeditionary Forces |

Set `STEAM_BRANCH=creatordlc` if your CDLCs require it.

## Headless Clients

```env
HEADLESS_CLIENTS=3
HEADLESS_CLIENTS_PROFILE=server-hc-$i
```

This spawns 3 headless client processes named `server-hc-0`, `server-hc-1`, `server-hc-2`. The entrypoint automatically injects `headlessclients[]` and `localclient[]` into a copy of your config.

## Networking

The compose file uses `network_mode: host` by default, which is recommended for game servers (UDP performance, correct client IPs). If you need bridged networking, comment out `network_mode: host` and uncomment the `ports:` section.

## Steam Guard

The Steam account used **must have Steam Guard disabled**. Create a dedicated Steam account for your server if needed — no game purchase is required to download dedicated server files.

## Updating

Simply restart the container:

```bash
docker compose down && docker compose up -d
```

SteamCMD will check for and apply updates automatically. Set `SKIP_INSTALL=true` if you want to start without checking for updates.

## License

MIT — see the reference implementation for original work by [brettmayson](https://github.com/brettmayson/arma3server).
