<#
ai-team-framework:generated

PreToolUse hook - Project-Scoped Safe Autopilot (v1.2.0), T2. Khoa native Write/Edit
trong project root da dang ky khi profile controlled-autopilot dang bat. KHONG phai
lop phong thu bo sung nhu pre-tool-use-guard.ps1 - day la BIEN GIOI CHINH cho
Write/Edit (muc 1/3/6/7 cua .ai-team/reports/v1.2.0-gate-2-implementation-plan.md,
Gate 2 APPROVED / Gate 3 OPEN theo chi thi trien khai Product Owner).

Silent-defer requirement (dung cho MOI profile khac 'controlled-autopilot', bao gom
mac dinh 'interactive'): KHONG doc stdin, KHONG in gi ra stdout/stderr, exit 0 ngay -
dam bao hanh vi v1.1.0 khong doi khi chua bat profile moi (backward compatibility,
muc XII chi thi trien khai).

Fail-closed (khac chu y voi pre-tool-use-guard.ps1 fail-open): day la bien gioi CHINH,
khong phai lop phong thu bo sung, nen MOI loi khong xu ly duoc (parse JSON loi, path
khong xac dinh duoc, exception noi bo) deu DENY, khong duoc cho qua. Day la danh doi
availability lay security theo dung yeu cau tuong minh cua Product Owner (muc III.1,
muc 3.0 Gate 2 plan: "fail-closed khi khong xac dinh chac chan").

Input JSON (PreToolUse, theo tai lieu Claude Code):
  { "session_id", "cwd", "hook_event_name": "PreToolUse", "tool_name", "tool_input" }
#>

$ErrorActionPreference = 'Stop'

function Allow {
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
            -Value ("[{0}] control-plane-guard: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
    } catch { }
}

# Silent-defer: kiem tra profile TRUOC KHI dong den stdin - dam bao KHONG anh huong gi
# den hanh vi hien co khi profile chua bat (mac dinh 'interactive').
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

    if ($toolName -ne 'Write' -and $toolName -ne 'Edit') { Allow; return }

    $filePath = [string]$payload.tool_input.file_path
    if ([string]::IsNullOrWhiteSpace($filePath)) {
        Deny -Reason "Khong xac dinh duoc file_path cua $toolName - fail-closed"
        return
    }
    if (-not $projectDir) {
        Deny -Reason 'Khong xac dinh duoc cwd cua PreToolUse payload - fail-closed'
        return
    }

    $result = Get-AiTeamFullPathValidation -RawPath $filePath -ProjectDir $projectDir `
        -HookScriptDir $PSScriptRoot -MustExist $false -CheckHardlinkAds

    if (-not $result.Allowed) {
        Deny -Reason "control-plane-guard tu choi $toolName vao '$filePath': $($result.Reason)"
        return
    }
    Allow
}
catch {
    Write-AiTeamHookErrorLog -ProjectDir $projectDir -Message ("Loi khong xu ly duoc (fail-closed): {0}" -f $_.Exception.Message)
    Deny -Reason "control-plane-guard gap loi noi bo, fail-closed theo dung thiet ke: $($_.Exception.Message)"
}
