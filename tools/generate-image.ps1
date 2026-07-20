<#
.SYNOPSIS
通过 ai-pixel 的 gpt-image-2 接口生成图片。

.EXAMPLE
.\tools\generate-image.ps1 "一只赛博朋克风格的猫"

.EXAMPLE
.\tools\generate-image.ps1 "等距视角的采矿基地" -Size 1536x1024 -Quality medium -OutputPath assets\concepts\mine-base.png
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [string]$Prompt,

    [ValidateSet('gpt-image-2')]
    [string]$Model = 'gpt-image-2',

    [ValidatePattern('^(auto|\d+x\d+)$')]
    [string]$Size = '1024x1024',

    [ValidateSet('low', 'medium', 'high', 'auto')]
    [string]$Quality = 'low',

    [ValidateSet('png', 'jpeg', 'webp')]
    [string]$OutputFormat = 'png',

    [string]$OutputPath,

    [string]$KeyFile = "$env:USERPROFILE\Desktop\key.txt",

    [string]$Endpoint = 'https://cf.ai-pixel.online/v1/images/generations',

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $KeyFile -PathType Leaf)) {
    throw "密钥文件不存在：$KeyFile"
}

# 每次调用实时读取，密钥不会持久化到项目或环境变量。
$apiKey = (Get-Content -LiteralPath $KeyFile -Raw).Trim()
if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw "密钥文件为空：$KeyFile"
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $OutputPath = Join-Path $PSScriptRoot "..\temp\imagegen\image-$timestamp.$OutputFormat"
}

$OutputPath = [IO.Path]::GetFullPath($OutputPath)
$outputDirectory = Split-Path -Parent $OutputPath
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

if ((Test-Path -LiteralPath $OutputPath) -and -not $Force) {
    throw "输出文件已存在：$OutputPath。若要覆盖，请添加 -Force。"
}

$body = @{
    model = $Model
    prompt = $Prompt
    size = $Size
    quality = $Quality
    output_format = $OutputFormat
} | ConvertTo-Json

try {
    $response = Invoke-RestMethod -Uri $Endpoint -Method Post -Headers @{
        Authorization = "Bearer $apiKey"
        'Content-Type' = 'application/json'
    } -Body $body -TimeoutSec 180

    # 兼容供应商返回 Base64 图片或临时下载地址两种格式。
    if ($response.data -and $response.data[0].b64_json) {
        [IO.File]::WriteAllBytes($OutputPath, [Convert]::FromBase64String($response.data[0].b64_json))
    } elseif ($response.data -and $response.data[0].url) {
        Invoke-WebRequest -Uri $response.data[0].url -OutFile $OutputPath -TimeoutSec 180
    } else {
        throw '接口响应不含 b64_json 或 url 图像数据。'
    }
} finally {
    # 释放内存中的密钥引用，避免后续命令意外复用。
    $apiKey = $null
}

$file = Get-Item -LiteralPath $OutputPath
[PSCustomObject]@{
    Model = if ($response.model) { $response.model } else { $Model }
    Path = $file.FullName
    Bytes = $file.Length
}
