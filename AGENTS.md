# my-demo-0712 项目规则

根目录 `C:/jhj/Develop/Project/my-demo-0712`。只读参考项目，迁移须获明确许可。会话禁用 `tpoa-` 前缀。

## 开工与派单

1. 从[主记忆](docs/MEMORY.md)按关键词查专题，再读命中的功能、规则和必要变更。按[派单流程](docs/rule/development-workflow.md)在每张单里列出实际文档路径、职责和验收方法。
2. 跨模块开发、性能优化和缺陷修复用 `task-loop` 先登记再派发。Main 只做只读诊断、编排、验收和文档治理。业务改动由已绑定的持久专题实施并回写，禁止临时代理代做。
3. 同项续原专题。独立模块异步并行，依赖或同文件写入按序交接。按宿主核实模型与推理深度，默认与发起会话一致，派单、续接、重试省略参数。用户明确指定优先，无法核实不启动。禁止另起推理 CLI 或独立模型接口。

## 实施底线

- 矿山小镇以居民自主采集、生产、建造和铺路为核心。引入手工微操前须获用户确认。
- 遵循 `C:/Users/jinghongjie/.agents/skills/karpathy-guidelines` 和[工程规范](docs/memory/README.md)。最小改动，保护未提交内容及关键逻辑，每个模块负责自身性能和回归。
- Godot 4.7.1-rc1 mono 技术问题先查本机只读[引擎文档](docs/memory/godot-mcp.md#引擎参考)，引用相对路径。
- 工具及美术选型先查 `C:/jhj/Develop/Project/art-reference/README.md`。UI 遵守[界面规则](docs/rule/ui-style-assets.md)，新增或替换图片遵守[画质规则](docs/rule/image-scaling-quality.md)。
- [三维制作](docs/memory/static-modeling.md)默认 Forma。仅经实证某一步不支持、说明影响并获用户确认后，该步可用 Blender。[建筑资产](docs/rule/building-art-workflow.md)用可编辑分件母模预渲染透明精灵。
- 严禁过度验收。用户能快速启动项目看到改动时，默认[用户视觉验收](docs/rule/runtime-acceptance.md#快速视觉验收)。只给入口和观察点，不为看效果写脚本、录屏或另派验收单。
- AI 实机验收限用户可见的前台窗口，禁止隐藏运行游戏。用隔离副本测试，保护玩家存档。仅按授权提交，禁交密钥、缓存、生成物及本机配置。

<!-- project-memory:index:start -->
memory_file: docs/MEMORY.md
memory_runtime: project-memory/
<!-- project-memory:index:end -->
