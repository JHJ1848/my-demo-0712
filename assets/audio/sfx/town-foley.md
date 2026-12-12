# 矿镇音效来源（2026-12-12）

十段文件直接来自 `output/town-foley-1212/` 试听包。沿用该包的截取、调速、分频滤波、淡入淡出和增益处理。下表的代号对应原作者及作品，许可依试听包的来源记录均为 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)。I、K 与 R 的文件名省略扩展名。

| 编号 | 运行时文件 | 取样 |
| --- | --- | --- |
| 01 | [选中建筑](ui/selection/entity-select.ogg) | R wood_03、wood_02，K metalClick，I click_001 |
| 02 | [选中人物](ui/selection/worker-select.ogg) | I drop_002、click_001，K cloth4 |
| 03 | [按钮](ui/interface/button.ogg) | I click_001，R wood_02，K metalLatch |
| 04 | [展开](ui/interface/panel-open.ogg) | K bookOpen、handleSmallLeather、metalClick、handleCoins，I drop_002、switch_002 |
| 05 | [收起](ui/interface/panel-close.ogg) | K cloth2、metalClick、bookClose，I drop_002，R wood_03 |
| 06 | [低声](worker/murmur-low.wav) | V Type 3 healed3、healed1 元音 |
| 07 | [高声](worker/murmur-high.wav) | V Type 2 healed2、Type 3 healed3 元音 |
| 08 | [采石](worker/gather-stone.wav) | B rock_break_0.ogg，R item_stone_02 |
| 09 | [采木](worker/gather-wood.wav) | G grass_1.ogg，R wood_02，K cloth4 |
| 10 | [广场提货](worker/material-pickup.wav) | K dropLeather，R item_wood_01、wood_03 |

- I 与 K 分别来自 Kenney 的 [Interface Sounds](https://opengameart.org/content/interface-sounds) 和 [50 RPG sound effects](https://opengameart.org/content/50-rpg-sound-effects)。
- R 来自 rubberduck 的 [80 CC0 RPG SFX](https://opengameart.org/node/86018)。
- V 来自 cicifyre / Cici Fyre 的 [Female RPG Voice Starter Pack](https://opengameart.org/content/female-rpg-voice-starter-pack)。两个音高使用同一位配音者的不同录音。
- B 来自 themightyglider 的 [Breaking Rock](https://opengameart.org/content/breaking-rock)，原页注明衍生自 [SoundCollectah](https://freesound.org/people/SoundCollectah/sounds/109360/)。
- G 来自 Delta12 Studio 的 [Rpg Sound Effect Pack](https://opengameart.org/content/rpg-sound-effect-pack)。

01、06、07、10 复用原资产库槽位。原文件可从 Git `0c64351` 对应路径恢复并重新导入。原选中声的来源见 [旧版授权记录](ui/selection/LICENSE.md)，原工人声的生成脚本为 `tools/make-worker-sounds.py`。
