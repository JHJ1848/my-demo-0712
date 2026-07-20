# 图片生成路由规则

## 会话注册

- 图片生成会话 ID：`019f6619-acce-7001-a55b-953e9f65a42f`
- 项目根路径：`C:\jhj\Develop\Project\my-demo-0712`

## 调度流程

1. Codex 必须先通过会话搜索或列表 API 检索上述精确 ID，并确认其 `cwd` 为项目根路径。
2. 仅在会话存在且 `cwd` 匹配时，才向该会话发送标准图片请求；否则报告无法路由，不得改投其他会话。
3. 该会话使用 `tools/generate-image.ps1` 执行图片生成；未指定输出路径时，图片写入 `temp/imagegen/`。

## 标准请求参数

```text
prompt: <必填图片提示词>
size: <可选，默认 1024x1024>
quality: <可选，默认 low>
output_format: <可选，默认 png>
output_path: <可选，默认 temp/imagegen/ 自动命名>
```

参数映射：`prompt` → `-Prompt`，`size` → `-Size`，`quality` → `-Quality`，`output_format` → `-OutputFormat`，`output_path` → `-OutputPath`。

此规则仅定义 Codex 应用内的会话检索和请求下发；`tools/generate-image.ps1` 是图片接口调用脚本，不能独立调用 Codex 会话。
