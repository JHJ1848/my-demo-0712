# 派单与交接

## 入队与归属

1. Main 从[主记忆](../MEMORY.md)用用户关键词查专题，在 `.agents/task-loop/sessions.json` 核对当前宿主、主会话、专题绑定和模型。插件检索优先使用单个关键词。多主题分别查找，必要时按注册路径指定目标。按任务 ID 和目标查重，在 `.agents/task-loop/todo.json` 保留原意、依赖和状态。
2. 同目标续原专题，跨模块按写入文件划界。素材交逻辑 ID，运行时负责消费。能[快速视觉验收](runtime-acceptance.md#快速视觉验收)时，派单写明「用户自验」，不另派验证工具。同一文件先交接再改。独立单发出后继续派下一单，按依赖收结果。
3. 只读诊断用 `EXPLORE`。已授权修改用 `WORK`，先读 `bugfix-dev` 和 Karpathy。读真实路径，区分参考与可写范围。工具选型先查共享工具库，美术加工注明母版、清单、尺寸和授权。

## 工作单示例

```text
[task_type: WORK] MAP-示例 | 修复小地图点击定位 | 主责 07 ui-interaction
开工  先加载当前宿主的 bugfix-dev，再读 Karpathy。原任务仅验证接线，本单处理映射。
用户目标  点击标点定位对应地块。保持缩放、边界夹紧和回城快捷键。
必读  AGENTS.md、docs/MEMORY.md、docs/memory/ui-interaction.md
规则  docs/rule/ui-style-assets.md、docs/rule/runtime-acceptance.md
可写  src/ui/minimap_control.gd、tools/smoke_minimap_registry.gd、docs/memory/ui-interaction.md
交接  沿用现有地图数据，禁止改清单和相机接口。
验收  用已有脚本核对投影点与边界。画面由用户自验，进入小镇 → 放大小地图 → 点击边缘标点，观察镜头落点。
```

每单替换成当次真实路径和用户原意。直接写明必读的专题、适用规则、验收入口与不可变行为，跨模块补接口提供方。队列和任务正文的白名单一致。探索单白名单为 `[]`，只交证据。

## 实施与收单

- 专题重读现状，留存白名单基线。做最小改动和针对性验证。超出范围先交接，避免覆盖并行改动。可复用结论按[记忆维护](../memory/README.md#记忆维护)更新。
- Main 用 `wait_threads` 收实报，复核差异、入口和未验项。用户自验只报操作路径和观察点，不等截图或重复验证。需独立对比时用同一场景和操作。
- 回执含任务 ID、改动文件、复现步骤、测试结果、证据路径和剩余限制。区分试作、已接入、已验证、待用户验收。只在所约定范围完成后关闭队列。
