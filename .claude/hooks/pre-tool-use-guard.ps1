<#
ai-team-framework:generated

PreToolUse hook - lop phong thu bo sung (defense in depth), KHONG phai co che chinh.
Co che chinh la "permissions" (allow/ask/deny) trong .claude/settings.json, vi day la
co che duoc chinh Claude Code thuc thi va cross-platform. Hook nay chi bat them cac
pattern kho bieu dien bang permission glob (vd doc file bang lenh doc noi dung gian tiep).

Input JSON schema (theo tai lieu Claude Code, cac field dung chung da on dinh tu lau):
  { "session_id", "cwd", "hook_event_name": "PreToolUse", "tool_name", "tool_input" }

Output: dung dong thoi 2 co che de tang do tin cay (tai lieu ghi nhan ca hai deu hop le
cho PreToolUse tai thoi diem bootstrap 2026-07 - CAN VERIFY THUC NGHIEM):
  - hookSpecificOutput.permissionDecision = "deny" | "allow"
  - decision = "block" (fallback) + exit code 2 khi block

Neu co loi khi parse/doc, script FAIL-OPEN (cho qua, exit 0) va ghi log loi vao
.ai-team/reports/hook-errors.log - khong duoc lam sap phien Claude Code chi vi hook loi.
#>

$ErrorActionPreference = 'Stop'

function Write-HookErrorLog {
    param([string]$ProjectDir, [string]$Message)
    try {
        if (-not $ProjectDir) { return }
        $logDir = Join-Path $ProjectDir '.ai-team\reports'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        $logFile = Join-Path $logDir 'hook-errors.log'
        $line = "[{0}] pre-tool-use-guard: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -Path $logFile -Value $line -Encoding UTF8
    } catch { }
}

function Allow {
    param([string]$Reason = 'ok')
    @{ hookSpecificOutput = @{ hookEventName = 'PreToolUse'; permissionDecision = 'allow' } } | ConvertTo-Json -Depth 6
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

$projectDir = $null
try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Allow; return }
    $payload = $raw | ConvertFrom-Json
    $projectDir = $payload.cwd

    $toolName = [string]$payload.tool_name
    $toolInput = $payload.tool_input

    # Cac pattern nguy hiem bo sung ma permission glob co the khong bat het duoc
    # (vd lenh doc gian tiep, alias, hoac ket hop lenh trong 1 chuoi Bash phuc tap).
    $dangerousBashPatterns = @(
        'push\s+.*--force',
        '--force.*push',
        'reset\s+--hard',
        'clean\s+-f',
        'rm\s+-rf\s+/',
        '\brm\b.*-rf.*/(\*|\.)',
        'DROP\s+TABLE',
        'DROP\s+DATABASE'
    )
    $secretPathPatterns = '\.env(\..+)?$|\.pem$|\.key$|id_rsa|credential|keystore|service-account.*\.json|\.p12$|\.jks$'

    if ($toolName -eq 'Bash' -or $toolName -eq 'PowerShell') {
        $cmd = [string]$toolInput.command
        if (-not $cmd) { Allow; return }
        foreach ($pattern in $dangerousBashPatterns) {
            if ($cmd -imatch $pattern) {
                Deny -Reason "Lenh Bash/PowerShell khop pattern nguy hiem bi chan boi pre-tool-use-guard: '$pattern'. Neu day la hanh dong hop le va can thiet, hay bao Product Owner de duyet thu cong qua Gate 4."
                return
            }
        }
        if ($cmd -imatch $secretPathPatterns -and $cmd -imatch '(cat|type|Get-Content|more|less)\s') {
            Deny -Reason "Lenh co dau hieu doc file credential/secret ('$cmd'). Bi chan boi pre-tool-use-guard."
            return
        }
        Allow; return
    }

    if ($toolName -eq 'Read') {
        $path = [string]$toolInput.file_path
        if ($path -and ($path -imatch $secretPathPatterns)) {
            Deny -Reason "Doc file trong nghi la credential/secret: '$path'. Bi chan boi pre-tool-use-guard."
            return
        }
        Allow; return
    }

    Allow
}
catch {
    Write-HookErrorLog -ProjectDir $projectDir -Message ("Loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Allow -Reason 'fail-open do loi hook'
}
