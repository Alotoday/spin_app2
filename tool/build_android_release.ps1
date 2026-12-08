<#
.SYNOPSIS
    Build release Android (APK + AAB) cho LuckyRound.

.DESCRIPTION
    Chạy tuần tự: clean -> pub get -> analyze -> test -> build apk release -> build appbundle release.
    Dừng ngay tại bước đầu tiên thất bại (không nuốt exit code).

    Cờ --dart-define USE_NEXT_GEN_SDK=true là BẮT BUỘC: thiếu cờ, app âm thầm rơi về
    Google Mobile Ads SDK legacy mà không có warning nào.

    Trước khi build: điền config/app_release.json (Rewarded + Interstitial thật,
    privacy_policy_url). Gradle dừng build release với thông báo rõ nếu thiếu.
    -ApiBaseUrl đổi địa chỉ AdHub (mặc định trong app: https://api.huongnguyenads.com).

    Script không đọc, không ghi và không log credential ký release
    (android/key.properties do Gradle tự đọc).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tool\build_android_release.ps1
#>

[CmdletBinding()]
param(
    [switch]$SkipClean,
    [string]$ApiBaseUrl = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot

function Invoke-Step {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )

    Write-Host ""
    Write-Host "==> $Name" -ForegroundColor Cyan
    Write-Host "    flutter $($Arguments -join ' ')" -ForegroundColor DarkGray

    & flutter @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "FAILED: $Name (exit code $LASTEXITCODE)"
    }
}

$nextGen = @('--dart-define', 'USE_NEXT_GEN_SDK=true')
if ($ApiBaseUrl -ne '') {
    $nextGen += @('--dart-define', "API_BASE_URL=$ApiBaseUrl")
}

try {
    $started = Get-Date

    if (-not $SkipClean) {
        Invoke-Step -Name 'flutter clean' -Arguments @('clean')
    }
    Invoke-Step -Name 'flutter pub get' -Arguments @('pub', 'get')
    Invoke-Step -Name 'flutter analyze' -Arguments @('analyze')
    Invoke-Step -Name 'flutter test' -Arguments @('test')
    Invoke-Step -Name 'flutter build apk --release' -Arguments (@('build', 'apk', '--release') + $nextGen)
    Invoke-Step -Name 'flutter build appbundle --release' -Arguments (@('build', 'appbundle', '--release') + $nextGen)

    $apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-release.apk'
    $aab = Join-Path $repoRoot 'build\app\outputs\bundle\release\app-release.aab'

    Write-Host ""
    Write-Host "==> Artifact" -ForegroundColor Cyan
    foreach ($path in @($apk, $aab)) {
        if (-not (Test-Path $path)) {
            throw "FAILED: artifact khong ton tai sau khi build: $path"
        }
        $hash = (Get-FileHash -Path $path -Algorithm SHA256).Hash
        $sizeMb = [math]::Round((Get-Item $path).Length / 1MB, 2)
        Write-Host "    $path"
        Write-Host "      size   : $sizeMb MB"
        Write-Host "      sha256 : $hash"
    }

    Write-Host ""
    Write-Host "BUILD OK in $([int]((Get-Date) - $started).TotalSeconds)s" -ForegroundColor Green
    exit 0
}
catch {
    Write-Host ""
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
finally {
    Pop-Location
}
