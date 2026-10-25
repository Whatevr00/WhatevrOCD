# Companion addon working copies

TestFlight 5.13 and FarmHud 10.3.0-release were copied from the local WoW
installation for personal edits shared through this repository. Each retains
its own TOC, libraries, license, and saved variables. Their original source and
license notices are included in their respective directories.

## Install on another computer

Download a release ZIP and extract its three top-level folders into WoW's
`Interface/AddOns` directory. Enable WhatevrOCD, TestFlight, and FarmHud in game.

If you clone the repository or use GitHub's Download ZIP instead, run the sync
command below with Git Bash installed. The default Windows destination is
`C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns`.
For a different installation, set the destination before running the command:

```powershell
$env:WOW_ADDON_DEST = 'D:\World of Warcraft\_retail_\Interface\AddOns\WhatevrOCD'
```

Saved settings in WoW's WTF directory are not included; this shares addon code.

## Edit and sync

Edit files in these folders, then run from the WhatevrOCD project root:

```powershell
& 'C:\Program Files\Git\bin\bash.exe' scripts/sync_to_wow.sh
```

The script syncs WhatevrOCD, TestFlight, and FarmHud into separate AddOns folders.
`WOW_ADDON_DEST`, when set, specifies the WhatevrOCD destination; personal addons
go into sibling directories. Personal addon sync copies files without deleting
extra destination files. Remove renamed or deleted files manually if necessary.

These working copies are included in Git and release archives, but are excluded
from the WhatevrOCD addon folder itself. Commit and push edits to share them with
another computer. Addon-manager updates can overwrite installed edits; the
working copies here remain available to re-sync.

## TestFlight tracker compatibility

On WoW 12.x, TestFlight's objective-tracker extensions are disabled. They modify
Blizzard's shared recipe tracker and queue its parent container's dirty callback,
which can reach restricted scenario/Maw aura reads under TestFlight taint.
The extra tracked-recipe details remain disabled. Reagents now appear in a
separate movable panel using Blizzard's NineSlice window and inset assets, with
Missing, To craft, Owned, and customer-provided sections. It appears when a recipe,
recraft, or crafting order is tracked and hides when nothing is tracked, even when
collapsed. Drag its title bar to move it; position and collapse state are saved
per character. When crafting or the Auction House is open, the panel docks to
the right of that window (the Auction House takes priority). It follows the
window as it moves and returns to its saved draggable position when both close.
Use `/tf tracker` or the Reagents Tracker setting to enable or
disable it. The panel hides during combat and restricted states, then refreshes after
combat or instance transitions. With Auctionator available and the Auction House
open, use **Shop missing reagents** to search for all missing materials, or click
an item row to search for that reagent with its quality and listed quantity.
Blizzard's native recipe tracking and TestFlight's
crafting UI remain available. Use `/reload` after syncing so previously installed
hooks are cleared.
