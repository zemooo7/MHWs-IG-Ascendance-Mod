# IG Ascendance

[English](./README.md) · **简体中文**

将《凌越》中改进后的操虫棍移植到 PC 版《怪物猎人：荒野》。

**[下载 v0.5.2 测试版 ZIP](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.5.2.zip)** · [REFramework](https://github.com/praydog/REFramework-nightly/releases) · [操作速查](#操作速查) · [常见问题](#常见问题)

适配 Steam 构建号 `26623353`，其他版本和多人联机暂未测试。

## 安装

1. 退出游戏。在 Steam 库里右击《怪物猎人：荒野》，选择「管理 → 浏览本地文件」。
2. 装好 [REFramework](https://github.com/praydog/REFramework-nightly/releases)。非 VR 模式只需把 `dinput8.dll` 放到 `MonsterHunterWilds.exe` 旁边。
3. **从 0.4.12 升级？** 请先[备份旧文件](#更新与卸载)，把 `reframework/autorun/IGGround.lua` 移到游戏目录外，避免新旧脚本同时加载。
4. 解压 Mod，把 **`pak_mods`** 和 **`reframework`** 一起复制到游戏目录，合并同名文件夹并覆盖 Mod 文件。**从 0.5.0 升级时，请同时替换 `pak_mods/IGBoostHUD.pak` 和 Lua 脚本。**
5. 启动游戏，按 **Insert** 打开 REFramework，确认已开启 **PAK Directory Loading**。如果刚刚开启，重启一次游戏。

`IGAscendance.lua` 和 `IGAscendance` 文件夹放在同一层。入口脚本会自动加载文件夹里的三个模块。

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

## 进训练场试试

装备操虫棍进入训练场，在纳刀状态下按 **Z** 或 **RB + Y + B**。发动**增幅抵消大车轮**后，增幅槽会消耗一格并开始计时。

松开发动按键，在旋转时按**鼠标左键**或 **Y** 接**猎虫连斩**。三色精华强化和增幅同时生效时，再按**鼠标右键**或 **B** 可使出增幅版飞圆斩。

进入三色精华强化状态后，试试在**飞圆斩**后按鼠标右键或 **B** 接**飞圆反旋斩**，再接**空中回避**。

## 操作速查

| 动作 | 默认键鼠 | Xbox 手柄 |
| --- | --- | --- |
| 增幅抵消大车轮 | Z | RB + Y + B |
| 增幅发动（飞圆斩或急袭斩期间） | 左 Shift 或 G | RB 或同时按下左右摇杆 |
| 普通攻击 | 鼠标左键 | Y |
| 特殊攻击 / 蓄力 | 鼠标右键 / 长按后松开 | B / 长按后松开 |
| 操虫【虫印标记Ⅰ】→ 操虫【虫印标记Ⅱ】 | R → R | RT → RT |
| 飞天翔突 / 急袭突刺 | 左右键同按或鼠标侧键 2 | Y + B |
| 回避 / 空中回避 | 空格 | A |
| 操虫【采集精华】 | R + 鼠标左键 | RT + Y |
| 操虫【召回猎虫】 | R + 鼠标右键 | RT + B |
| 跳跃 | R + 空格 | RT + A |
| 集中模式 | 按住鼠标侧键 1 或按左 Alt 切换 | LT |

用**飞天翔突**起跳，在空中再按一次相同的组合键就能接**急袭突刺**。具体派生取决于强化精华和输入时机。

即使在游戏里改过键，Mod 仍按默认键位识别输入。两种设备同时操作时，手柄优先。

## 更新与卸载

先退出游戏。更新前，把两个 PAK 和已安装的 Lua 文件备份到游戏目录外。从 0.5.1 升级只需覆盖四个 Lua 文件，两个 PAK 没有变化。要[回退到 0.5.0](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.5.0.zip)，请恢复该版本的 `IGBoostHUD.pak` 和四个 Lua 文件。

卸载时只移除上图中的六个文件。要[回退到 0.4.12](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.4.12.zip)，移除新版的四个 Lua 文件，再恢复该版本的 `IGGround.lua` 和两个 PAK。共用文件夹和 `dinput8.dll` 请保留。

## 常见问题

- **打不开菜单？** 检查 `dinput8.dll` 的位置和 REFramework 菜单快捷键。
- **提示找不到模块？** 对照上面的目录，确认三个模块都在 `reframework/autorun/IGAscendance/` 里。
- **新动作没生效？** 在 REFramework 中找到 `IG Ascendance 0.5.2`，确认两个 PAK 都已加载，并勾选 `Enable controller and keyboard/mouse routes`。
- **看不到增幅槽？** 检查 `IGBoostHUD.pak` 和 `Native boost gauge` 选项。
- **鼠标侧键 2 没反应？** 松开手柄按键，关闭菜单，试试同时按鼠标左右键。

[反馈问题](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/issues)时，请附上游戏版本、输入设备、强化精华和按键顺序。如需提供日志，可在 `re2_framework_log.txt` 中搜索 `[IG25]`，贴出来前请隐去个人路径。

感谢 [LumineBot/Ascendance](https://github.com/LumineBot/Ascendance) 提供转换后的界面资源，以及增幅槽和红色精华倒计时的实现参考。

本项目为非官方玩家 Mod。动作与界面资源来自《怪物猎人：荒野》及《凌越》测试版，相关权利归各自权利人所有。
