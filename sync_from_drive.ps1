<#
.SYNOPSIS
    自动从 Google Drive (G:\我的云端硬盘\PVTT) 查找最新的增量 .bundle 补丁，
    清理本地工作区后拉取合并到本地 main 分支，并同步推送到 GitHub origin/main。
.EXAMPLE
    .\sync_from_drive.ps1
    .\sync_from_drive.ps1 -NoPush
#>
param(
    [string]$DriveDir = "G:\我的云端硬盘\PVTT",
    [string]$Branch = "main",
    [switch]$NoPush
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $DriveDir)) {
    Write-Host "[错误] 找不到 Google Drive 目录: $DriveDir" -ForegroundColor Red
    exit 1
}

$latest = Get-ChildItem -Path $DriveDir -Filter "pvtt*_inc*.bundle" -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (-not $latest) {
    $latest = Get-ChildItem -Path $DriveDir -Filter "*.bundle" -File |
        Where-Object { $_.Name -ne "pvtt.bundle" } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

if (-not $latest) {
    Write-Host "[错误] 在 $DriveDir 中未找到任何增量 .bundle 文件。" -ForegroundColor Red
    exit 1
}

Write-Host "[PVTT 同步] 发现最新补丁包: $($latest.Name) ($($latest.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')))" -ForegroundColor Cyan

Write-Host "[PVTT 同步] 正在清理本地工作区 (git checkout . && git clean -f -fd) ..." -ForegroundColor Yellow
git checkout .
git clean -f -fd

Write-Host "[PVTT 同步] 正在合并到 $Branch ..." -ForegroundColor Yellow
git pull "$($latest.FullName)" $Branch
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] git pull 失败，请检查分支状态或冲突。" -ForegroundColor Red
    exit $LASTEXITCODE
}

if (-not $NoPush) {
    Write-Host "[PVTT 同步] 正在推送到 origin/$Branch ..." -ForegroundColor Yellow
    git push origin $Branch
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[警告] 本地合并成功，但 git push origin $Branch 失败，请检查网络或凭据。" -ForegroundColor DarkYellow
        exit $LASTEXITCODE
    }
}

Write-Host "[PVTT 同步] 全部完成！当前最新提交:" -ForegroundColor Green
git log --oneline -n 3
