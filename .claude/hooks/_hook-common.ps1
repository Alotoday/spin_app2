<#
ai-team-framework:generated

Ham dung chung cho 3 hook TaskCreated/TaskCompleted/TeammateIdle. Dot-source tu moi
hook script bang: . (Join-Path $PSScriptRoot '_hook-common.ps1')

Khong phai mot hook doc lap - installer copy file nay cung thu muc .claude/hooks/ nhung
khong duoc khai bao trong settings.json.template (khong co hook_event_name rieng).
#>

function Get-AiTeamReportsDir {
    param([Parameter(Mandatory = $true)][string]$ProjectDir)
    $dir = Join-Path $ProjectDir '.ai-team\reports'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    return $dir
}

function Write-HookErrorLog {
    # Log loi KHONG xu ly duoc (exception trong chinh hook) - giu ten file/hanh vi cu
    # de tuong thich nguoc voi tai lieu/vi du da tham chieu '.ai-team/reports/hook-errors.log'.
    param(
        [string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookName,
        [Parameter(Mandatory = $true)][string]$Message
    )
    try {
        if (-not $ProjectDir) { return }
        $dir = Get-AiTeamReportsDir -ProjectDir $ProjectDir
        Add-Content -Path (Join-Path $dir 'hook-errors.log') -Encoding UTF8 `
            -Value ("[{0}] {1}: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $HookName, $Message)
    } catch { }
}

function Write-HookAuditLog {
    <#
    Ghi 1 dong du lieu DA LAM SACH cho MOI lan hook chay (khong phu thuoc allow/block/
    fail-open). KHONG ghi payload tho, transcript, secret, token, noi dung file nhay
    cam. Chi ghi: timestamp, hook event, task_id, teammate_name, gate, action, reason
    (da cat bot), retry_count.
    #>
    param(
        [string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookEvent,
        [string]$TaskId,
        [string]$TeammateName,
        [string]$Gate,
        [Parameter(Mandatory = $true)][string]$Action,
        [string]$Reason,
        [string]$RetryCount
    )
    try {
        if (-not $ProjectDir) { return }
        $dir = Get-AiTeamReportsDir -ProjectDir $ProjectDir
        $safeReason = ''
        if ($Reason) {
            $safeReason = ($Reason -replace '[\r\n]+', ' ')
            if ($safeReason.Length -gt 300) { $safeReason = $safeReason.Substring(0, 300) + '...' }
        }
        $taskIdOut = '-'; if ($TaskId) { $taskIdOut = $TaskId }
        $teammateOut = '-'; if ($TeammateName) { $teammateOut = $TeammateName }
        $gateOut = '-'; if ($Gate) { $gateOut = $Gate }
        $retryOut = '-'; if ($RetryCount) { $retryOut = $RetryCount }
        $line = "[{0}] event={1} action={2} task_id={3} teammate_name={4} gate={5} retry={6} reason={7}" -f `
            (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $HookEvent, $Action, $taskIdOut, $teammateOut, $gateOut, $retryOut, $safeReason
        Add-Content -Path (Join-Path $dir 'hook-audit.log') -Encoding UTF8 -Value $line
    } catch { }
}

function Test-HookDiagnosticMode {
    return ($env:AI_TEAM_HOOK_DIAGNOSTIC -eq '1' -or $env:AI_TEAM_HOOK_DIAGNOSTIC -eq 'true')
}

function Write-HookDiagnosticLog {
    <#
    CHI ghi khi bat che do chan doan qua bien moi truong AI_TEAM_HOOK_DIAGNOSTIC=1.
    MAC DINH TAT. Dung de xac dinh thuc nghiem cac chi tiet payload chua duoc tai lieu
    hoa day du (vd cau truc file trong thu muc task cua team). CO THE chua du lieu
    nhay cam trong payload goc - chi bat thu cong khi dieu tra co kiem soat, khong bao
    gio bat mac dinh trong production.
    #>
    param(
        [string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookName,
        [Parameter(Mandatory = $true)][string]$RawPayload
    )
    if (-not (Test-HookDiagnosticMode)) { return }
    try {
        if (-not $ProjectDir) { return }
        $dir = Get-AiTeamReportsDir -ProjectDir $ProjectDir
        Add-Content -Path (Join-Path $dir 'hook-diagnostic.log') -Encoding UTF8 `
            -Value ("[{0}] {1} RAW PAYLOAD: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $HookName, $RawPayload)
    } catch { }
}

function Deny-WithStderr {
    <#
    Decision-control CHINH THUC (theo tai lieu Claude Code hien hanh) cho ca 3 event
    TaskCreated/TaskCompleted/TeammateIdle: exit code 2 + ly do qua STDERR. Voi exit
    code 2, moi JSON tren stdout BI BO QUA hoan toan - vi vay KHONG in JSON ra stdout
    o day.

    KHONG dung {"continue": false} cho enforcement thong thuong: field nay lam DUNG
    HAN teammate (hanh vi giong Stop hook), khac hoan toan muc dich "chan HANH DONG
    nay, teammate van tiep tuc lam viec binh thuong" ma ca 3 hook nay huong toi.
    #>
    param([Parameter(Mandatory = $true)][string]$Reason)
    [Console]::Error.WriteLine($Reason)
    exit 2
}

function Allow-Silent {
    # exit 0, khong in gi ra stdout (tranh output thua khong can thiet).
    exit 0
}
