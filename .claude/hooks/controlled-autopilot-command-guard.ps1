<#
ai-team-framework:generated

PreToolUse hook - Project-Scoped Safe Autopilot (v1.2.0), T6. Chan Bash/PowerShell
trong profile controlled-autopilot: CHI cho phep dung dung 2 hinh dang lenh co dinh
(muc 2/6/7/XI cua .ai-team/reports/v1.2.0-gate-2-implementation-plan.md, Gate 2
APPROVED / Gate 3 OPEN theo chi thi trien khai Product Owner):

  1) JSON-request cho 6 data action (create_directory/copy_path/move_path/rename_path/
     delete_path/restore_path) - EXACT command goi project-file-guard.ps1 -RequestFile
     <path duoi .ai-team/autopilot-requests/>. Khop dung -> ALLOW ngay (khong dialog,
     dung y thiet ke cua structured action).

  2) 4 exact command approve_* (approve_delete/approve_restore_overwrite/
     approve_move_path/approve_rename_path) - CHI nhan -Action va -OperationId, KHONG
     nhan path/source/destination/hash/risk/extra argument. Khop dung VA hop le (dung 1
     trong 4 ten action, OperationId dang GUID) -> SILENT-DEFER (exit 0, KHONG in gi ca)
     de permissions.ask (rule tinh trong settings.json) la NGUON DUY NHAT tao dialog -
     KHONG duoc de ca hook lan permissions.ask cung tao ASK (chi thi Product Owner
     tuong minh). Trong hoac gan giong approve_* nhung sai cu phap -> DENY ro rang.

  3) Moi lenh Bash/PowerShell khac (kem raw shell mutation: rm/del/Remove-Item/mkdir/
     cp/mv/ren/powershell -Command/-EncodedCommand/cmd /c/bash -c/sh -c/chained
     command/pipe/redirection cho mutation, hoac bat ky lenh nao khac khong khop 2
     hinh dang tren) -> DENY fail-closed (muc XI).

Silent-defer requirement cho MOI profile khac 'controlled-autopilot': KHONG doc
stdin, KHONG in gi ra stdout/stderr, exit 0 ngay.

Fail-closed cho moi loi noi bo (khac pre-tool-use-guard.ps1 fail-open) - day la bien
gioi CHINH cho Bash/PowerShell trong profile nay, khong phai lop phong thu bo sung.
#>

$ErrorActionPreference = 'Stop'

function Allow {
    @{ hookSpecificOutput = @{ hookEventName = 'PreToolUse'; permissionDecision = 'allow' } } | ConvertTo-Json -Depth 6
    exit 0
}

function SilentDefer {
    # Exit 0, KHONG in gi ra stdout/stderr - de permissions.ask (rule tinh) la nguon
    # DUY NHAT tao dialog cho 4 action approve_*. Xem block comment dau file.
    exit 0
}

function Deny {
    param([string]$Reason)
    $out = @{
        decision = 'block'
        reason = $Reason
        hookSpecificOutput = @{
            hookEventName = 'PreToolUse'
            permissionDecision = 'deny'
            permissionDecisionReason = $Reason
        }
    }
    $out | ConvertTo-Json -Depth 6
    exit 2
}

function Write-AiTeamHookErrorLog {
    param([string]$ProjectDir, [string]$Message)
    try {
        if (-not $ProjectDir) { return }
        $logDir = Join-Path $ProjectDir '.ai-team\reports'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        Add-Content -Path (Join-Path $logDir 'hook-errors.log') -Encoding UTF8 `
            -Value ("[{0}] controlled-autopilot-command-guard: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
    } catch { }
}

if ($env:AI_TEAM_AUTOPILOT_PROFILE -ne 'controlled-autopilot') {
    exit 0
}

$projectDir = $null
try {
    . (Join-Path $PSScriptRoot 'project-root-lib.ps1')

    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Deny -Reason 'Payload PreToolUse rong - fail-closed'; return }
    $payload = $raw | ConvertFrom-Json
    $projectDir = [string]$payload.cwd
    $toolName = [string]$payload.tool_name

    if ($toolName -ne 'Bash' -and $toolName -ne 'PowerShell') { exit 0 }

    $cmd = [string]$payload.tool_input.command
    if ([string]::IsNullOrWhiteSpace($cmd)) { Deny -Reason 'Lenh Bash/PowerShell rong trong profile controlled-autopilot - fail-closed'; return }
    $cmd = $cmd.Trim()

    if (-not $projectDir) { Deny -Reason 'Khong xac dinh duoc cwd - fail-closed'; return }

    $consistency = Test-AiTeamProjectRootConsistency -HookScriptDir $PSScriptRoot -ProjectDir $projectDir
    if (-not $consistency.Ok) {
        Deny -Reason "Project root chua dang ky hop le - fail-closed: $($consistency.Reason)"
        return
    }
    $root = $consistency.RegisteredRoot

    $guardScript = Join-Path $PSScriptRoot 'project-file-guard.ps1'
    $guardScriptEscaped = [regex]::Escape($guardScript)
    $requestDir = Join-Path $root '.ai-team\autopilot-requests'
    $requestDirEscaped = [regex]::Escape($requestDir)

    # --- Hinh dang 1: JSON-request cho 6 data action ---
    $jsonRequestPattern = '^powershell(\.exe)?\s+-NoProfile\s+-ExecutionPolicy\s+Bypass\s+-File\s+"' + $guardScriptEscaped + '"\s+-RequestFile\s+"' + $requestDirEscaped + '\\[A-Za-z0-9_\-]+\.json"\s*$'
    if ($cmd -match $jsonRequestPattern) {
        Allow
        return
    }

    # --- Hinh dang 2: 4 exact command approve_* ---
    $approveActionPattern = '^powershell(\.exe)?\s+-NoProfile\s+-ExecutionPolicy\s+Bypass\s+-File\s+"' + $guardScriptEscaped + '"\s+-Action\s+(approve_delete|approve_restore_overwrite|approve_move_path|approve_rename_path)\s+-OperationId\s+([0-9A-Za-z][0-9A-Za-z\-]{5,63})\s*$'
    if ($cmd -match $approveActionPattern) {
        SilentDefer
        return
    }

    # --- Trong nhu dang co gang goi project-file-guard.ps1 nhung SAI cu phap ---
    if ($cmd -match [regex]::Escape('project-file-guard.ps1')) {
        Deny -Reason "Lenh co dang goi project-file-guard.ps1 nhung KHONG khop dung 1 trong 2 hinh dang lenh co dinh cho phep - fail-closed (malformed command): '$cmd'"
        return
    }

    # --- Moi lenh Bash/PowerShell khac trong profile nay deu bi tu choi (muc XI) ---
    Deny -Reason "Raw shell khong duoc phep trong profile controlled-autopilot - chi 2 hinh dang lenh co dinh (JSON-request 6 data action / exact command approve_*) duoc allowlist: '$cmd'"
}
catch {
    Write-AiTeamHookErrorLog -ProjectDir $projectDir -Message ("Loi khong xu ly duoc (fail-closed): {0}" -f $_.Exception.Message)
    Deny -Reason "controlled-autopilot-command-guard gap loi noi bo, fail-closed theo dung thiet ke: $($_.Exception.Message)"
}
