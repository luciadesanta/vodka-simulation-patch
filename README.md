# vodka-simulation-patch

In-memory simulation-step cap patcher for GTA VI (Xbox Series build v1.0.2.1) running through VODKA or LARP.

## What it does

The title clamps its simulation step to **1/15 s (0.06666667 s)**. Below 15 rendered FPS, the world can fall behind real time and appear to run in slow motion.

This patcher raises the cap to **150 ms** by default, allowing the world to advance closer to real time at lower frame rates. The cap can be adjusted from **70 ms to 250 ms** in the GUI.

**This changes world simulation timing, not FPS.** The game still renders at the same frame rate.

## Requirements

- Windows x64 with built-in Windows PowerShell.
- The GTA VI Xbox Series v1.0.2.1 title running through VODKA or LARP.

## Usage

1. Start the game through VODKA or LARP and wait until the title is running.
2. Double-click `Launch-VodkaSimulationPatch.cmd`.
3. Select the detected game process. If the list is empty, press **Refresh** after entering the game.
4. Leave the cap at 150 ms or choose another value, then click **Apply simulation patch**.
5. Click **Read status** to inspect the current cap, or **Restore stock value** to return it to 66.67 ms.

The helper detects the mapped game image in a compatible runner process; it does not rely on Foxhound's process name.

## Important caveats

- **RAM-only:** no files are changed. The patch disappears when the game process exits; apply it again after relaunching.
- **Build-specific:** intended for GTA VI Xbox Series build **v1.0.2.1**. The helper checks the mapped image size and known timing code signatures, and refuses to write if they do not match.
- **Not an FPS fix:** at 8 FPS the game still renders at 8 FPS; the patch aims to keep world timing closer to real time.
- **Use a conservative cap:** very large simulation steps can make physics unstable. Start at 150 ms and restore stock if gameplay behaves worse.
- **Permissions:** run the helper at the same privilege level as VODKA/LARP.
- **Offline single-player only.**
- **Not runtime-verified on VODKA:** this port includes build checks, but has not been tested against a live VODKA session.
- Do not upload game files, `.rpf` archives, shader caches, logs, saves, or runtime SDK folders.

## Controls

| Control | Default | What it does |
| --- | ---: | --- |
| Process list | Detected on launch | Selects a running compatible game process |
| Simulation cap | 150 ms | Maximum game simulation step; adjustable from 70–250 ms |
| **Refresh** | — | Scans for the mapped game image again |
| **Apply simulation patch** | — | Applies the selected cap in memory |
| **Read status** | — | Reads the current cap without changing it |
| **Restore stock value** | 66.67 ms | Restores the game's stock simulation-step cap |

## Files

- `VodkaSimulationPatch.ps1` — PowerShell GUI and memory patcher.
- `Launch-VodkaSimulationPatch.cmd` — launches the helper using 64-bit Windows PowerShell.

## Credits and references

- [FoxPatch](https://github.com/mahmoud247/foxpatch) — original simulation-step cap patch and behavior reference.
- [VODKA](https://github.com/skuza-oss/vodka) — VODKA runner source.
- [LARP](https://github.com/larpcity/larp) — related runner source.

## Disclaimer

This patcher was written with AI assistance (PowerShell and Win32 API calls via `Add-Type`). It is not affiliated with Rockstar Games, VODKA, LARP, or NVIDIA. The memory offsets are specific to the supported game build; use at your own risk.

portwatch-verify-bggr7peac0ks
