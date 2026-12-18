# IG Ascendance · 操虫棍「凌越」

《怪物猎人：荒野》PC 版操虫棍 Mod。在训练场和可使用武器的野外区域，体验增幅大车轮、飞天翔突、逆飞圆和空中派生。支持手柄和默认键鼠操作。

**[下载 v0.4.12 测试版 ZIP](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/archive/refs/tags/v0.4.12.zip)**　·　[REFramework 下载](https://github.com/praydog/REFramework-nightly/releases)　·　[操作速查](#操作速查)　·　[更新与卸载](#更新与卸载)

适配基准为 Steam 构建号 `26623353`。其他游戏版本和多人联机兼容性尚未验证，建议先在单人训练场试用。

## 安装

1. **退出游戏，找到游戏目录。** 在 Steam 库中右击《怪物猎人：荒野》，选择「管理」→「浏览本地文件」。找到 `MonsterHunterWilds.exe` 所在的文件夹。
2. **安装 REFramework。** 已安装支持《荒野》和 PAK 目录加载的版本可跳过。普通非 VR 安装只需从 [REFramework 官方发布页](https://github.com/praydog/REFramework-nightly/releases) 的压缩包中取出 `dinput8.dll`，放到 `MonsterHunterWilds.exe` 旁边。
3. **解压本页顶部的 Mod ZIP。** 打开最外层的版本文件夹，把里面的 `pak_mods` 和 `reframework` 两个文件夹一起复制到游戏目录。合并已有文件夹，保留其他 Mod。遇到同名文件时，先按下方的[更新步骤](#更新与卸载)备份。
4. **检查 PAK 加载。** 启动游戏，按 `Insert` 打开 REFramework，确认 `PAK Directory Loading` 已开启。若刚开启，完全退出游戏并重新启动。自定义 PAK 列表应包含 `IGGallery.pak` 和 `IGBoostHUD.pak`。

安装后的目录应如下。Mod 自身只有两个 PAK 和一个 Lua 脚本，保留原文件名即可。

```text
MonsterHunterWilds/
├── MonsterHunterWilds.exe
├── dinput8.dll
├── pak_mods/
│   ├── IGGallery.pak
│   └── IGBoostHUD.pak
└── reframework/
    └── autorun/
        └── IGGround.lua
```

## 第一次使用

在 REFramework 的脚本菜单中找到 **IG Ascend 0.4.12**，保持默认选项并关闭菜单。装备操虫棍进入训练场，等待猎虫界面和增幅槽出现。

训练场初始为 600 点。收刀站稳，面对空地按 **Z**，手柄同时按 **RB + Y + B**。大车轮发动后应消耗 200 点，增幅槽切换到计时显示。远离木桩可以避免命中回充影响观察。

## 操作速查

| 操作 | 默认键鼠 | Xbox 手柄 |
| --- | --- | --- |
| 增幅发动动作（大车轮） | Z | RB + Y + B |
| 飞圆斩、急袭斩中途增幅 | 左 Shift 或 G | RB 或同时按下左右摇杆 |
| 普通攻击 | 鼠标左键 | Y |
| 特殊攻击、蓄力 | 鼠标右键，按住后松开 | B，按住后松开 |
| 印斩接后续印击 | 短按 R → 再短按 R | 短按 RT → 再短按 RT |
| 飞天翔突、空中急袭突刺等双键派生 | 左右键同按或侧键 2 | Y + B |
| 地面、空中回避 | 空格 | A |
| 发虫 / 召回 | R + 左键 / R + 右键 | RT + Y / RT + B |
| 撑杆跳 | R + 空格 | RT + A |
| 集中模式 | 按住侧键 1 或左 Alt 切换 | LT |

**Z** 可以收刀起手。**G** 只在允许增幅的时机生效。三灯时可以在飞圆斩后按右键或 B 尝试逆飞圆，起跳后用空格或 A 回避。双键派生取决于灯色和前一招，飞天翔突起跳后可在派生窗口再按一次双键接下戳。

本版按默认物理键识别 Mod 输入，游戏原生操作仍受自定义改键影响。手柄按键优先，组合键请在同一设备上完成。鼠标侧键编号、输入时序与提示图标仍在测试中。

## 更新与卸载

操作前完全退出游戏。更新时，把以下三个旧文件备份到游戏目录以外，再整套复制新版。卸载时只移除这三个文件。要回退就恢复同一版本的三份备份。

- `pak_mods/IGGallery.pak`
- `pak_mods/IGBoostHUD.pak`
- `reframework/autorun/IGGround.lua`

不要删除共用文件夹或其他 Mod 使用的 `dinput8.dll`。[REFramework 会自动加载](https://cursey.github.io/reframework-book/#automatic-loading) `autorun` 下的 Lua 脚本，请把旧脚本副本移出该目录。

## 常见问题

| 现象 | 先检查 |
| --- | --- |
| Insert 无反应 | 检查 `dinput8.dll` 的位置和 REFramework 菜单快捷键。 |
| 菜单中没有 IG Ascend | 检查是否把 ZIP 最外层的版本文件夹一起放进了游戏目录。 |
| 有菜单，动作未生效 | 核对两个 PAK 的加载状态和 `Enable controller and keyboard/mouse routes`，暂时停用其他修改操虫棍动作的 Mod 后复测。 |
| 有动作，没显示增幅槽 | 检查 `IGBoostHUD.pak` 和 `Native boost gauge` 选项。 |
| 键鼠无响应 | 松开手柄按键，关闭菜单，再试默认键位。侧键 2 可以用左右键同按替代。 |

如需[反馈问题](https://github.com/zemooo7/MHWs-IG-Ascendance-Mod/issues)，请提供游戏版本、输入设备、灯色和按键顺序。可在游戏目录的 `re2_framework_log.txt` 里搜索 `[IG25] 0.4.12 ready` 和 `[IG25] Gate armed training`，分别确认脚本启动和训练场启用状态。只贴相关日志片段，先隐去个人路径。

本项目为非官方玩家 Mod。动作与界面包含来自《怪物猎人：荒野》及「凌越」测试版的游戏资源。游戏及相关素材的权利归各自权利人所有。
