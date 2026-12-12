VODKA Simulation Step Patch

Purpose
This ports FoxPatch's low-FPS simulation-step cap adjustment to VODKA/LARP. It raises the game's maximum simulation step from the stock 66.67 ms to 150 ms by default, so the world can advance close to real time at lower rendered frame rates. It does not raise or pin FPS.

Files
- Launch-VodkaSimulationPatch.cmd: double-click to open the tool.
- VodkaSimulationPatch.ps1: the PowerShell GUI and memory patch implementation.

Use
1. Start VODKA and enter the game.
2. Double-click Launch-VodkaSimulationPatch.cmd.
3. Select the detected game process. If the list is empty, press Refresh after entering the game.
4. Leave the cap at 150 ms and choose Apply simulation patch.
5. Use Read status to inspect the current value. Use Restore stock value to return to 66.67 ms.

Compatibility and safety
- Targets the GTA VI Xbox Series game image v1.0.2.1 (image size 0x0B06D000). It checks the game timing code signatures before writing and refuses unknown builds.
- Detects the mapped title image in VODKA/LARP-style runner processes rather than assuming the host executable is named Foxhound.
- The patch is RAM-only. It does not edit game or runner files, and it disappears when the game process exits.
- It changes only the simulation-step cap. The optional frame-rate patch in FoxPatch is not included.
- Run the helper at the same privilege level as VODKA. Use only for offline single-player play.
- Higher simulation caps can make physics unstable at very low FPS. Start with 150 ms; restore stock if the game behaves worse.

Adapted behavior reference: https://github.com/mahmoud247/foxpatch
VODKA source: https://github.com/skuza-oss/vodka