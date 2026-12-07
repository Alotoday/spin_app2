<#
ai-team-framework:generated

PreToolUse hook - Graphify Checkpoint Auto-Refresh (delta v1.2.1), muc III chi thi trien
khai. Danh dau GRAPH_DIRTY khi native Write/Edit tao/sua mot source file co anh huong
cau truc - KHONG rebuild ngay (chi ghi nhan, refresh that su chi xay ra o checkpoint qua
task-completed-quality-guard.ps1 + graphify-refresh.ps1).

Self-gate BANG FILE (khac 2 hook v1.2.0 dung env var AI_TEAM_AUTOPILOT_PROFILE): kiem tra
'.ai-team/graphify-state.json' co ton tai KHONG truoc khi doc stdin - neu project KHONG
duoc cai voi -EnableGraphify (khong co file nay), hook thoat ngay (exit 0, khong doc
stdin, khong in gi) - dam bao KHONG anh huong bat ky project nao chua bat Graphify.
Day la ly do hook nay duoc dang ky KHONG DIEU KIEN trong settings.json.template (giong
tien le da co cua control-plane-guard.ps1/controlled-autopilot-command-guard.ps1 o
v1.2.0 - ca hai cung silent-defer khi dieu kien gate cua chung khong khop).

Fail-safe TUYET DOI: day la lop tien ich (khong phai security boundary) - MOI loi deu bi
nuot va luon Allow, khong bao gio duoc phep chan mot Write/Edit hop le chi vi loi trong
chinh hook nay.
#>

$ErrorActionPreference = 'Stop'

function Allow {
    exit 0
}

$projectDir = $null
try {
    . (Join-Path $PSScriptRoot 'project-root-lib.ps1')

    # Doc payload truoc de lay 'cwd' (khong doan project root tu noi khac) - nhung day
    # KHONG phai vi pham silent-defer: ta van doc it nhat 1 lan de biet project nao dang
    # goi, giong het cach 2 hook v1.2.0 doc payload TRUOC khi kiem tra dieu kien gate cua
    # rieng chung. Neu payload rong/loi -> Allow ngay, khong lam gi them (fail-open).
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Allow; return }
    $payload = $raw | ConvertFrom-Json
    $projectDir = [string]$payload.cwd
    $toolName = [string]$payload.tool_name

    if ($toolName -ne 'Write' -and $toolName -ne 'Edit') { Allow; return }
    if (-not $projectDir) { Allow; return }

    if (-not (Test-AiTeamGraphifyConfigured -ProjectRoot $projectDir)) { Allow; return }

    $filePath = [string]$payload.tool_input.file_path
    if ([string]::IsNullOrWhiteSpace($filePath)) { Allow; return }

    $registeredRoot = Get-AiTeamRegisteredProjectRoot -ProjectDir $projectDir
    if (-not $registeredRoot) { Allow; return }

    $fullPath = $filePath
    if (-not [System.IO.Path]::IsPathRooted($filePath)) { $fullPath = Join-Path $registeredRoot $filePath }
    $fullPath = [System.IO.Path]::GetFullPath($fullPath)

    $containment = Test-AiTeamPathContainment -CandidatePath $fullPath -RootPath $registeredRoot
    if (-not $containment.Contained) { Allow; return }

    $relative = $fullPath.Substring($registeredRoot.Length).TrimStart('\', '/')
    Add-AiTeamGraphifyDirtyFile -ProjectRoot $registeredRoot -RelativePath $relative
    Allow
}
catch {
    # Fail-safe tuyet doi - khong ghi log day du de tranh chinh viec ghi log lam cham
    # duong dan Write/Edit thuong xuyen; im lang Allow la du (day khong phai bien gioi
    # bao mat, mat 1 dirty-mark khong gay hau qua ngoai viec GRAPH_STALE duoc phat hien
    # muon hon o lan kiem tra freshness ke tiep).
    Allow
}
