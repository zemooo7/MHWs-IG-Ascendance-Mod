# IG Ascendance

**English** · [简体中文](./README.cn.md)

This mod brings the reworked Insect Glaive from *Ascendance* to *Monster Hunter Wilds* on PC.

**[Download v0.5.2 pre-release (ZIP)](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.5.2.zip)** · [REFramework](https://github.com/praydog/REFramework-nightly/releases) · [Controls](#controls) · [Troubleshooting](#troubleshooting)

Steam build `26623353` · Other builds and multiplayer are untested.

## Installation

1. Close the game. In Steam, right-click **Monster Hunter Wilds** and choose **Manage → Browse local files**.
2. Install [REFramework](https://github.com/praydog/REFramework-nightly/releases) if needed. For non-VR play, put just `dinput8.dll` next to `MonsterHunterWilds.exe`.
3. **Upgrading from 0.4.12?** Move `reframework/autorun/IGGround.lua` outside the game folder first. Leaving both scripts in `autorun` loads the mod twice. [Back up your files](#updates-and-removal) before upgrading.
4. Unzip the mod and copy **`pak_mods`** and **`reframework`** into the game folder. Merge existing folders and replace the mod files. **Upgrading from 0.5.0?** Make sure to replace `pak_mods/IGBoostHUD.pak` along with the Lua files.
5. Start the game, press **Insert** and check **PAK Directory Loading** in REFramework. If you just enabled it, restart the game.

Keep `IGAscendance.lua` next to the `IGAscendance` folder. It loads all three modules automatically.

```text
MonsterHunterWilds/
├── pak_mods/
│   ├── IGGallery.pak
│   └── IGBoostHUD.pak
└── reframework/
    └── autorun/
        ├── IGAscendance.lua
        └── IGAscendance/
            ├── actions.lua
            ├── combat.lua
            └── ui.lua
```

## Try it out

Equip the Insect Glaive and head to the Training Area. With your weapon sheathed, press **Z** or **RB + Y + B**. **Boosted Offset Spiral** consumes one stock of the Boost Gauge and starts the timer.

Release the buttons during the spin, then **left-click** or tap **Y** for **Kinsect Slash Combo**. With Boost and all three extracts active, **right-click** or tap **B** to follow up with a boosted **Tornado Slash**.

With all three extracts, you can also **right-click** or press **B** after **Tornado Slash** for **Inverted Tornado Slash**. Once airborne, try a **Midair Evade**.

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

Close the game. Back up the two PAK files and the installed Lua files outside the game folder before replacing them. Upgrading from 0.5.1 only requires replacing the four Lua files. Both PAK files are unchanged. To [roll back to 0.5.0](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.5.0.zip), restore that version’s `IGBoostHUD.pak` and all four Lua files.

To uninstall, remove only the six files shown above. To [roll back to 0.4.12](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.4.12.zip), remove all four new Lua files and restore that version’s `IGGround.lua` and both PAK files. Leave shared folders and `dinput8.dll` in place.

## Troubleshooting

- **No menu?** Check the location of `dinput8.dll` and your REFramework menu key.
- **Module not found?** Check the folder layout above. All three modules belong in `reframework/autorun/IGAscendance/`.
- **No new moves?** Look for `IG Ascendance 0.5.2` in REFramework. Check that both PAK files are listed and `Enable controller and keyboard/mouse routes` is on.
- **Missing Boost Gauge?** Check `IGBoostHUD.pak` and the `Native boost gauge` option.
- **Mouse 5 not working?** Release any controller buttons, close the menu and click the left and right buttons together.

[Report an issue](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/issues) with your game build, input device, extracts and button sequence. If you include lines from `re2_framework_log.txt`, look for `[IG25]` and remove personal paths before posting.

Thanks to [LumineBot/Ascendance](https://github.com/LumineBot/Ascendance) for the converted HUD panels and the reference implementation for the Boost Gauge and red extract timer.

Unofficial fan mod. Motion and UI assets come from *Monster Hunter Wilds* and the *Ascendance* beta. All rights belong to their respective owners.
