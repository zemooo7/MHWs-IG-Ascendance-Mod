# IG Ascendance

**English** · [简体中文](./README.cn.md)

This mod brings the reworked Insect Glaive from *Ascendance* to *Monster Hunter Wilds* on PC.

**[Download v0.4.12 pre-release (ZIP)](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.4.12.zip)** · [REFramework](https://github.com/praydog/REFramework-nightly/releases) · [Controls](#controls) · [Troubleshooting](#troubleshooting)

Steam build `26623353` · Other builds and multiplayer are untested.

## Installation

1. Close the game. In Steam, right-click **Monster Hunter Wilds** and choose **Manage → Browse local files**.
2. Install [REFramework](https://github.com/praydog/REFramework-nightly/releases) if needed. For non-VR play, put just `dinput8.dll` next to `MonsterHunterWilds.exe`.
3. Unzip the mod. Open the folder inside the ZIP and copy **`pak_mods`** and **`reframework`** into the game folder. Merge existing folders. If you're updating, [back up the old files first](#updates-and-removal).
4. Start the game, press **Insert** and check **PAK Directory Loading** in REFramework. If you just enabled it, restart the game.

Check that the three files are in place.

```text
MonsterHunterWilds/
├── pak_mods/
│   ├── IGGallery.pak
│   └── IGBoostHUD.pak
└── reframework/
    └── autorun/
        └── IGGround.lua
```

## Try it out

Equip the Insect Glaive and head to the Training Area. With your weapon sheathed, press **Z** or **RB + Y + B**. **Boosted Offset Spiral** consumes one stock of the Boost Gauge and starts the timer.

With all three extracts, **right-click** or press **B** after **Tornado Slash** to perform **Inverted Tornado Slash**. Once airborne, try a **Midair Evade**.

## Controls

| Action | Default keyboard and mouse | Xbox controller |
| --- | --- | --- |
| Boosted Offset Spiral | Z | RB + Y + B |
| Boost during Tornado Slash or Descending Slash | Left Shift or G | RB or click both sticks together |
| Normal Attack | Left click | Y |
| Special Attack / Charge | Right click / hold and release | B / hold and release |
| Kinsect: Mark Target I → Kinsect: Mark Target II | R → R | RT → RT |
| Rising Leaping Strike / Descending Thrust | Both mouse buttons or Mouse 5 | Y + B |
| Evade / Midair Evade | Space | A |
| Kinsect: Harvest Extract | R + left click | RT + Y |
| Kinsect: Recall | R + right click | RT + B |
| Vault | R + Space | RT + A |
| Focus Mode | Hold Mouse 4 or toggle with Left Alt | LT |

After **Rising Leaping Strike**, repeat the input in midair for **Descending Thrust**. Follow-ups depend on your extracts and timing.

The mod uses the default keys even if you remap them in-game. Controller inputs take priority.

## Updates and removal

Close the game first. To update, back up the three mod files outside the game folder, then copy in the new set. To uninstall, remove only those three files. Leave shared folders and `dinput8.dll` in place.

Keep old Lua files out of `autorun`. [REFramework loads every Lua script in that folder](https://cursey.github.io/reframework-book/#automatic-loading).

## Troubleshooting

- **No menu?** Check the location of `dinput8.dll` and your REFramework menu key.
- **No new moves?** Look for `IG Ascend 0.4.12` in REFramework. Check that both PAK files are listed and `Enable controller and keyboard/mouse routes` is on.
- **Missing Boost Gauge?** Check `IGBoostHUD.pak` and the `Native boost gauge` option.
- **Mouse 5 not working?** Release any controller buttons, close the menu and click the left and right buttons together.

[Report an issue](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/issues) with your game build, input device, extracts and button sequence. If you include lines from `re2_framework_log.txt`, look for `[IG25]` and remove personal paths before posting.

Unofficial fan mod. Motion and UI assets come from *Monster Hunter Wilds* and the *Ascendance* beta. All rights belong to their respective owners.
