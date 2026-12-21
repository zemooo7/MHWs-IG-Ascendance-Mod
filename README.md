# IG Ascendance

**English** · [简体中文](./README.cn.md)

This mod brings the reworked Insect Glaive from *Ascendance* to *Monster Hunter Wilds* on PC.

## Installation

1. Close the game. In Steam, right-click **Monster Hunter Wilds** and select **Manage → Browse local files**. This opens the folder containing `MonsterHunterWilds.exe`.
2. If you don't have [REFramework](https://github.com/praydog/REFramework-nightly/releases) installed, download the build for Monster Hunter Wilds and place `dinput8.dll` next to `MonsterHunterWilds.exe`.
3. [Download the mod (ZIP)](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/releases/download/v0.5.4/MHWs-IG-Ascendance-v0.5.4.zip) and extract it. Copy **`pak_mods`** and **`reframework`** directly into the game folder. Merge folders if prompted.
4. Launch the game and press **Insert** to open REFramework. Make sure **PAK Directory Loading** is enabled. If you just turned it on, restart the game.

```text
MonsterHunterWilds/
├── MonsterHunterWilds.exe
├── dinput8.dll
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

To check the installation, equip an Insect Glaive in the Training Area. With your weapon sheathed, press **Z** or **RB + Y + B** (default controls) to perform **Boosted Offset Spiral**.

## Key bindings

Change regular attacks, Kinsect controls, and evasion in the game's control settings. The mod follows your active layout.

In the game's **keyboard settings**, select the melee layout or your Insect Glaive preset. **Boost Action** (default **Z**) and **Activate Boost** (default **G**) are in the weapon controls section. Set either key column and confirm when leaving the list. The mod stores the two shortcuts in `reframework/data/IGAscendance.json`.

---

Thanks to [LumineBot/Ascendance](https://github.com/LumineBot/Ascendance) for the converted HUD panels and for showing how the Boost Gauge, red extract timer and Kinsect Powder attachment work.

Unofficial fan mod. Motion and UI assets come from *Monster Hunter Wilds* and the *Ascendance* beta. All rights belong to their respective owners.
