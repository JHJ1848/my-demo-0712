# 资产分层、按需烘焙与目录管理规范 (Asset Pipeline Architecture)

本文档定义当前项目及后续美术资源扩张时的系统级资产分层、目录布局与按需烘焙加载机制，彻底杜绝资源混堆与安装包体积膨胀。

---

## 一、三层资产目录与权责划分

所有美术资源严格划分为以下三层，禁止跨层乱放或运行时越权加载：

```text
my-demo-0712/
├── assets/
│   ├── source/                       [第一层：母图源库 (Master Source)]
│   │   ├── scenario/<scenario_id>/   # 场景专属原始高清母图（背景、地表大图）
│   │   ├── building/                 # 建筑最高清设计源图
│   │   ├── decoration/               # 树木、岩石、植被原始源图
│   │   ├── road/                     # 道路母图及路网原图
│   │   ├── role/                     # 角色设计图与序列帧大图
│   │   └── ui/                       # UI 背景、九宫格板、图标矢量/高清母图
│   │
│   ├── processed/                    [第二层：发布分发库 (Release Distribution)]
│   │   ├── manifest.json             # 唯一受控元数据清单 (登记 logical_id, display_px, hash)
│   │   ├── common/                   # 全局通用轻量标志 (如 selected 标框)
│   │   ├── <scenario_id>/            # 场景基础包基准图 (1x/2x 离线烘焙版)
│   │   └── ui/                       # UI 核心板面、基础小图标 (标准尺寸)
│   │
└── user://cache/textures/            [第三层：运行时本地缓存 (Client Runtime Cache)]
    └── <asset_id>/<hash>_<WxH>.ctex  # 首次加载按需烘焙的多分辨率图层缓存
```

### 层级红线与约束
1. **第一层（`assets/source/` 母图源库）**：
   - 必须且仅存放原始最高清素材（Master PNG/PSD）。
   - **严禁运行时直接加载**：游戏客户端代码（`src/`）严禁引用 `assets/source/` 下的任何路径，避免无谓占用显存与安装包空间。
   - 随 Git 仓库或外部资源仓库管理，为单一事实源。
2. **第二层（`assets/processed/` 发布分发库）**：
   - 随安装包/发布包打包的静态位图。只存放首屏与核心游玩必需的基础基准贴图。
   - 必须通过 `tools/prescale_images.py` 分步烘焙，并登记于 `manifest.json`，严禁未经审计的超大母图直接入库。
3. **第三层（`user://cache/textures/` 客户端按需本地缓存）**：
   - 游戏运行态按需生成，**不计入安装包体积**。
   - 高清图层、超大背景切片或多分辨率自适应图层，在首次进入对应场景或打开对应 UI 时，由客户端后台线程/启动阶段异步烘焙生成并落盘。

---

## 二、首次加载按需烘焙与加载机制 (On-Demand Baking Pipeline)

当需要引入高精艺术图层（如超高精度矿山背景、大型装饰层、多 DPI 视网膜 UI）时，统一遵循以下运行时加载流程：

```text
[场景/模块请求 Asset ID]
          │
          ▼
   检查运行时内存引用? ──(是)──► 直接返回 Texture
          │(否)
          ▼
   检查 user://cache/ 是否存在有效缓存? (<hash>_<target_size>)
     ├──(是)──► FileAccess 快速加载本地缓存 -> 存入内存 -> 返回
     │
     └──(否)──► [首次加载触发本地烘焙]
                 1. 读取基础或源贴图 (Image.load)
                 2. 检查缩放倍率，采用多步分级 Lanczos 下采样至目标分辨率
                 3. 执行 Alpha Bleeding 扩展边缘像素色彩，杜绝黑/白杂边
                 4. 写入 user://cache/textures/<asset_id>/<hash>_<WxH>.png
                 5. 实例化 ImageTexture 并接入场景渲染
```

### 关键工程规则
1. **缓存有效性与 Hash 防过期机制**：
   - 缓存文件名包含源文件内容的 SHA256/哈希截断码与目标分辨率（如 `main_bg_a1f9c8_1920x1080.png`）。
   - 若后续母图被热更或替换，哈希不一致将自动触发重新烘焙，杜绝脏缓存。
2. **平滑异步与防掉帧（Lazy & Async）**：
   - 必须在场景切换的 Loading 进度条期间或通过 `WorkerThreadPool` 异步线程执行下采样运算与磁盘写回，禁止在 `_process` 帧主线程中直接执行大图 Lanczos 重采样。
3. **自动配额与垃圾回收（Cache Cleanup）**：
   - `user://cache/textures/` 设置最大磁盘配额（例如 500MB）。超出配额时按 LRU（最近最少使用）淘汰非当前场景的缓存文件。

---

## 三、资源导入与审计门禁

1. **命名规范**：
   - 全部使用小写英文字母加中划线命名（例如 `bg-mountain-distant.png`、`panel-crafting-tray.png`），禁止中文文件名或空格。
2. **manifest.json 权威登记**：
   - 每一个需在游戏内渲染的资源必须包含：
     ```json
     {
       "logical_id": "main.building.lumberjack",
       "source_path": "assets/source/building/lumberjack.png",
       "runtime_path": "assets/processed/main/building/lumberjack.png",
       "display_px": [160, 107],
       "category": "building"
     }
     ```
3. **提交与合入门禁**：
   - 新增艺术资源前，必须运行 `python tools/audit_image_scale.py` 确保无 `ratio < 0.25` 的越级缩小项。
   - 所有运行时位图必须符合安全防混叠比例区间。
