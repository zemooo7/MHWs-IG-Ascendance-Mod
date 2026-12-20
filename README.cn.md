# IG Ascendance

[English](./README.md) · **简体中文**

将《凌越》中改进后的操虫棍移植到 PC 版《怪物猎人：荒野》。

## 安装

1. 退出游戏。在 Steam 库里右键点击《怪物猎人：荒野》，选择「管理 → 浏览本地文件」。打开的文件夹里应该能看到 `MonsterHunterWilds.exe`。
2. 如果还没装 [REFramework](https://github.com/praydog/REFramework-nightly/releases)，下载《怪物猎人：荒野》对应的版本，把 `dinput8.dll` 放到 `MonsterHunterWilds.exe` 旁边。
3. [下载 Mod 压缩包](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.5.3.zip)并解压，把里面的 **`pak_mods`** 和 **`reframework`** 两个文件夹直接复制到游戏目录，遇到同名文件夹时选择合并。
4. 启动游戏，按 **Insert** 打开 REFramework，确认已开启 **PAK Directory Loading**。如果刚刚开启，重启一次游戏。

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

装好后，装备操虫棍进入训练场，纳刀时按 **Z** 或 **RB + Y + B**，能使出**增幅抵消大车轮**就说明安装成功了。

---

感谢 [LumineBot/Ascendance](https://github.com/LumineBot/Ascendance) 提供转换后的界面资源，以及增幅槽、红色精华倒计时和猎虫粉尘附着的实现参考。

本项目为非官方玩家 Mod。动作与界面资源来自《怪物猎人：荒野》及《凌越》测试版，相关权利归各自权利人所有。
