<#
ai-team-framework:generated

Project-Scoped Safe Autopilot (v1.2.0) - executor T3/T4/T5. Gate 2 APPROVED, Gate 3
OPEN theo chi thi trien khai chinh thuc cua Product Owner
(.ai-team/reports/v1.2.0-gate-2-implementation-plan.md muc 2/5/6).

KHONG phai PreToolUse hook - day la script THUC THI duoc goi qua Bash SAU KHI
controlled-autopilot-command-guard.ps1 da cho phep dung 1 trong 2 hinh dang lenh co
dinh:

  1) -RequestFile <path .json duoi .ai-team/autopilot-requests/> - cho 6 data action
     (create_directory/copy_path/move_path/rename_path/delete_path/restore_path).
  2) -Action <approve_delete|approve_restore_overwrite|approve_move_path|
     approve_rename_path> -OperationId <id> - xac nhan 1 pending operation da tao
     truoc do (chi nhan dung 2 tham so nay, KHONG nhan path/source/destination/hash/
     risk - muc III.3 chi thi trien khai).

Ket qua ghi ra STDOUT dang JSON @{ success; action; message; data } + exit code
(0 = thanh cong, 1 = tu choi/loi nghiep vu - deny, khong phai crash).

Pending-operation state machine (muc IX/X chi thi trien khai): filename la nguon su
that DUY NHAT (pending.json/processing.json/finalized.json/failed.json qua atomic
rename) - KHONG luu field 'state' trung trong JSON.
#>

[CmdletBinding()]
param(
    [string]$RequestFile,
    [string]$Action,
    [string]$OperationId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'project-root-lib.ps1')

# ---------------------------------------------------------------------------
# Output / logging helpers
# ---------------------------------------------------------------------------
function Write-ResultJson {
    param(
        [Parameter(Mandatory = $true)][bool]$Success,
        [string]$ActionName = '',
        [Parameter(Mandatory = $true)][string]$Message,
        $Data = $null
    )
    $out = @{ success = $Success; action = $ActionName; message = $Message; data = $Data }
    $out | ConvertTo-Json -Depth 10 -Compress
    if ($Success) { exit 0 } else { exit 1 }
}

function Write-AiTeamGuardErrorLog {
    param([string]$ProjectDir, [string]$Message)
    try {
        if (-not $ProjectDir) { return }
        $logDir = Join-Path $ProjectDir '.ai-team\reports'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        Add-Content -Path (Join-Path $logDir 'hook-errors.log') -Encoding UTF8 `
            -Value ("[{0}] project-file-guard: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
    } catch { }
}

function Write-AiTeamAutopilotAuditLog {
    param([string]$ProjectDir, [string]$ActionName, [string]$Outcome, [string]$Detail)
    try {
        if (-not $ProjectDir) { return }
        $logDir = Join-Path $ProjectDir '.ai-team\reports'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        $safeDetail = ($Detail -replace '[\r\n]+', ' ')
        if ($safeDetail.Length -gt 300) { $safeDetail = $safeDetail.Substring(0, 300) + '...' }
        Add-Content -Path (Join-Path $logDir 'autopilot-audit.log') -Encoding UTF8 `
            -Value ("[{0}] action={1} outcome={2} detail={3}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $ActionName, $Outcome, $safeDetail)
    } catch { }
}

# ---------------------------------------------------------------------------
# Reference scan (muc 5 buoc 5, muc 12 gioi han da biet: text-search, khong AST)
# ---------------------------------------------------------------------------
$script:AiTeamScanExcludeDirs = @('.git', 'node_modules', '.ai-team\quarantine', '.ai-team\autopilot-requests', 'vendor', '.ai-team-backup', 'graphify-out')
$script:AiTeamScanTextExtensions = @('.ts', '.tsx', '.js', '.jsx', '.dart', '.php', '.py', '.rb', '.go', '.java', '.kt', '.cs', '.json', '.yaml', '.yml', '.md', '.html', '.vue', '.svelte', '.xml', '.toml', '.txt', '.cfg', '.ini', '.env', '.gradle', '.properties')

function Get-AiTeamReferenceScan {
    <#
    Text-search pattern cu the (khong AST parse - gioi han da biet, muc 12) tim
    import/require/include/use/route/config/test/manifest/build-config/asset
    reference/path hard-code toi TargetRelativePath. Tra ve @{ ScanOk; ReferencingFiles;
    Count; Error }.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$TargetRelativePath
    )
    try {
        $targetRelFwd = $TargetRelativePath.Replace('\', '/')
        $targetRelBack = $TargetRelativePath.Replace('/', '\')
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($TargetRelativePath)
        $leafName = Split-Path -Leaf $TargetRelativePath

        $patterns = @()
        if ($targetRelFwd) { $patterns += [regex]::Escape($targetRelFwd) }
        if ($targetRelBack -ne $targetRelFwd) { $patterns += [regex]::Escape($targetRelBack) }
        if ($leafName) { $patterns += [regex]::Escape($leafName) }
        if ($baseName -and $baseName.Length -ge 3) { $patterns += [regex]::Escape($baseName) }
        $combined = ($patterns | Select-Object -Unique) -join '|'
        if (-not $combined) { return @{ ScanOk = $true; ReferencingFiles = @(); Count = 0; Error = $null } }

        $allFiles = Get-ChildItem -LiteralPath $ProjectRoot -Recurse -File -Force -ErrorAction Stop
        $matchedFiles = @()
        foreach ($f in $allFiles) {
            $rel = $f.FullName.Substring($ProjectRoot.Length).TrimStart('\')
            $skip = $false
            foreach ($ex in $script:AiTeamScanExcludeDirs) {
                if ($rel -like "$ex\*" -or $rel -eq $ex) { $skip = $true; break }
            }
            if ($skip) { continue }
            # Khong tu tham chieu chinh no.
            if ([string]::Equals($rel, $TargetRelativePath.TrimStart('\'), [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            if ($f.Extension -notin $script:AiTeamScanTextExtensions) { continue }
            try {
                $hit = Select-String -LiteralPath $f.FullName -Pattern $combined -SimpleMatch:$false -Encoding UTF8 -ErrorAction Stop -Quiet
                if ($hit) { $matchedFiles += $rel }
            } catch {
                # 1 file loi doc (binary/encoding la) khong lam hong toan bo scan, nhung phai
                # ghi nhan la scan KHONG day du (muc 5 buoc 7: scan loi/khong day du -> HIGH).
                return @{ ScanOk = $false; ReferencingFiles = $matchedFiles; Count = $matchedFiles.Count; Error = "Loi doc file khi scan: $($f.FullName): $($_.Exception.Message)" }
            }
        }
        return @{ ScanOk = $true; ReferencingFiles = $matchedFiles; Count = $matchedFiles.Count; Error = $null }
    } catch {
        return @{ ScanOk = $false; ReferencingFiles = @(); Count = 0; Error = $_.Exception.Message }
    }
}

function Test-AiTeamHighValuePath {
    <# Muc 5 buoc 7 - config/route/controller/model/service/migration/public API (best-effort keyword match tren relative path). #>
    param([Parameter(Mandatory = $true)][string]$RelativePath)
    $p = $RelativePath.Replace('\', '/').ToLowerInvariant()
    $highValuePatterns = @(
        'config', 'route', 'controller', '[\\/]model', 'service', 'migration',
        'public[\\/]api', 'api[\\/]public', '\.env', 'settings\.', 'webpack', 'vite\.config',
        'pubspec\.yaml', 'composer\.json', 'package\.json'
    )
    foreach ($pat in $highValuePatterns) {
        if ($p -match $pat) { return $true }
    }
    return $false
}

function Get-AiTeamDeleteRisk {
    <# Muc 5 buoc 7 CHOT - LOW/MEDIUM/HIGH, UNKNOWN luon quy ve HIGH. #>
    param(
        [Parameter(Mandatory = $true)][int]$ReferenceCount,
        [Parameter(Mandatory = $true)][bool]$ScanOk,
        [Parameter(Mandatory = $true)][bool]$IsDirectory,
        [Parameter(Mandatory = $true)][bool]$IsHighValue
    )
    if ($IsDirectory) { return 'HIGH' }
    if (-not $ScanOk) { return 'HIGH' }
    if ($IsHighValue) { return 'HIGH' }
    if ($ReferenceCount -ge 4) { return 'HIGH' }
    if ($ReferenceCount -ge 1) { return 'MEDIUM' }
    return 'LOW'
}

# ---------------------------------------------------------------------------
# Quarantine (muc 5.1/5.2)
# ---------------------------------------------------------------------------
function New-AiTeamQuarantineBackup {
    <#
    Copy toan bo noi dung TargetCanonicalPath (file hoac thu muc, giu nguyen relative
    tree) vao <root>\.ai-team\quarantine\<OperationId>\payload\, ghi manifest.json
    (path goc, timestamp, risk, SHA-256 tung file). Tra ve @{ ManifestHash; ManifestPath; PayloadDir }.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$TargetCanonicalPath,
        [Parameter(Mandatory = $true)][string]$TargetRelativePath,
        [Parameter(Mandatory = $true)][string]$OperationId,
        [Parameter(Mandatory = $true)][string]$Risk,
        $ImpactReport
    )
    $opDir = Join-Path $ProjectRoot ".ai-team\quarantine\$OperationId"
    $payloadDir = Join-Path $opDir 'payload'
    New-Item -ItemType Directory -Path $payloadDir -Force | Out-Null

    $entries = @()
    if (Test-Path -LiteralPath $TargetCanonicalPath -PathType Container) {
        $files = @(Get-ChildItem -LiteralPath $TargetCanonicalPath -Recurse -File -Force)
        foreach ($f in $files) {
            $relInTree = $f.FullName.Substring($TargetCanonicalPath.Length).TrimStart('\')
            $destPath = Join-Path $payloadDir $relInTree
            $destParent = Split-Path -Parent $destPath
            if (-not (Test-Path $destParent)) { New-Item -ItemType Directory -Path $destParent -Force | Out-Null }
            Copy-Item -LiteralPath $f.FullName -Destination $destPath -Force
            $entries += [PSCustomObject]@{
                relative_in_tree = $relInTree.Replace('\', '/')
                sha256 = (Get-AiTeamFileSha256 -Path $f.FullName)
                size_bytes = $f.Length
            }
        }
    } else {
        $leafName = Split-Path -Leaf $TargetCanonicalPath
        $destPath = Join-Path $payloadDir $leafName
        Copy-Item -LiteralPath $TargetCanonicalPath -Destination $destPath -Force
        $entries += [PSCustomObject]@{
            relative_in_tree = $leafName
            sha256 = (Get-AiTeamFileSha256 -Path $TargetCanonicalPath)
            size_bytes = (Get-Item -LiteralPath $TargetCanonicalPath).Length
        }
    }

    $manifest = [PSCustomObject]@{
        operation_id = $OperationId
        original_relative_path = $TargetRelativePath.Replace('\', '/')
        created_at = (Get-Date).ToString('o')
        risk = $Risk
        entries = $entries
        impact_report = $ImpactReport
    }
    $manifestPath = Join-Path $opDir 'manifest.json'
    ($manifest | ConvertTo-Json -Depth 10) | Set-Content -Path $manifestPath -Encoding UTF8
    $manifestHash = Get-AiTeamFileSha256 -Path $manifestPath
    return @{ ManifestHash = $manifestHash; ManifestPath = $manifestPath; PayloadDir = $payloadDir; OperationDir = $opDir }
}

# ---------------------------------------------------------------------------
# Pending-operation state machine (muc IX/X)
# ---------------------------------------------------------------------------
function Get-AiTeamOperationDir {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [Parameter(Mandatory = $true)][string]$OperationId)
    return (Join-Path $ProjectRoot ".ai-team\quarantine\$OperationId")
}

function New-AiTeamPendingOperationRecord {
    <# Tao pending.json (schema_version/operation_id/action/snapshot/impact_report_hash/risk/quarantine_manifest_hash/created_at/expires_at). #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$OperationId,
        [Parameter(Mandatory = $true)][string]$ActionName,
        [Parameter(Mandatory = $true)]$Snapshot,
        [string]$ImpactReportHash = '',
        [Parameter(Mandatory = $true)][string]$Risk,
        [string]$QuarantineManifestHash = '',
        [int]$TtlHours = 24
    )
    $opDir = Get-AiTeamOperationDir -ProjectRoot $ProjectRoot -OperationId $OperationId
    if (-not (Test-Path $opDir)) { New-Item -ItemType Directory -Path $opDir -Force | Out-Null }
    $now = Get-Date
    $record = [PSCustomObject]@{
        schema_version = 1
        operation_id = $OperationId
        action = $ActionName
        snapshot = $Snapshot
        impact_report_hash = $ImpactReportHash
        risk = $Risk
        quarantine_manifest_hash = $QuarantineManifestHash
        created_at = $now.ToString('o')
        expires_at = $now.AddHours($TtlHours).ToString('o')
    }
    $pendingPath = Join-Path $opDir 'pending.json'
    ($record | ConvertTo-Json -Depth 10) | Set-Content -Path $pendingPath -Encoding UTF8
    return $record
}

function Get-AiTeamOperationStateFile {
    <# Tra ve @{ State; Path; Record } - filename la nguon su that DUY NHAT (muc IX). #>
    param([Parameter(Mandatory = $true)][string]$OperationDir)
    $order = @(
        @{ Name = 'finalized'; File = 'finalized.json' },
        @{ Name = 'failed'; File = 'failed.json' },
        @{ Name = 'processing'; File = 'processing.json' },
        @{ Name = 'pending'; File = 'pending.json' }
    )
    foreach ($o in $order) {
        $p = Join-Path $OperationDir $o.File
        if (Test-Path -LiteralPath $p) {
            $record = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
            return @{ State = $o.Name; Path = $p; Record = $record }
        }
    }
    return @{ State = 'none'; Path = $null; Record = $null }
}

function Get-AiTeamFreshDeleteSnapshot {
    param([Parameter(Mandatory = $true)][string]$CanonicalPath, [Parameter(Mandatory = $true)][string]$RelativePath)
    if (Test-Path -LiteralPath $CanonicalPath -PathType Container) {
        return [PSCustomObject]@{
            type = 'directory'; path = $RelativePath.Replace('\', '/')
            tree_manifest_sha256 = (Get-AiTeamTreeManifestHash -DirectoryPath $CanonicalPath)
        }
    } else {
        $handleInfo = Get-AiTeamNativeFileHandleInfo -Path $CanonicalPath
        $fileId = $null; if ($handleInfo.Ok) { $fileId = $handleInfo.FileId }
        return [PSCustomObject]@{
            type = 'file'; path = $RelativePath.Replace('\', '/')
            sha256 = (Get-AiTeamFileSha256 -Path $CanonicalPath)
            file_id = $fileId
            size_bytes = (Get-Item -LiteralPath $CanonicalPath).Length
        }
    }
}

function Compare-AiTeamDeleteSnapshot {
    param($Stored, $Fresh)
    if ($Stored.type -ne $Fresh.type) { return $false }
    if ($Stored.type -eq 'directory') {
        return ([string]$Stored.tree_manifest_sha256 -eq [string]$Fresh.tree_manifest_sha256)
    }
    return ([string]$Stored.sha256 -eq [string]$Fresh.sha256 -and [string]$Stored.file_id -eq [string]$Fresh.file_id -and [string]$Stored.size_bytes -eq [string]$Fresh.size_bytes)
}

# ---------------------------------------------------------------------------
# Action handlers - 6 data action
# ---------------------------------------------------------------------------
function Invoke-AiTeamCreateDirectory {
    param($ProjectRoot, $HookScriptDir, $ReqPath)
    if (-not $ReqPath) { return @{ Success = $false; Message = "Thieu 'path'" } }
    $v = Get-AiTeamFullPathValidation -RawPath $ReqPath -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $false
    if (-not $v.Allowed) { return @{ Success = $false; Message = $v.Reason } }
    if (Test-Path -LiteralPath $v.CanonicalPath) {
        return @{ Success = $false; Message = "Da ton tai, khong silent-overwrite: $ReqPath" }
    }
    New-Item -ItemType Directory -Path $v.CanonicalPath -Force | Out-Null
    Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $ReqPath
    return @{ Success = $true; Message = "Da tao thu muc: $ReqPath" }
}

function Invoke-AiTeamCopyPath {
    param($ProjectRoot, $HookScriptDir, $ReqSource, $ReqDestination, $Overwrite)
    if (-not $ReqSource -or -not $ReqDestination) { return @{ Success = $false; Message = "Thieu 'source'/'destination'" } }
    $vs = Get-AiTeamFullPathValidation -RawPath $ReqSource -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $true
    if (-not $vs.Allowed) { return @{ Success = $false; Message = "Source: $($vs.Reason)" } }
    $vd = Get-AiTeamFullPathValidation -RawPath $ReqDestination -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $false
    if (-not $vd.Allowed) { return @{ Success = $false; Message = "Destination: $($vd.Reason)" } }
    $destExists = Test-Path -LiteralPath $vd.CanonicalPath
    if ($destExists -and -not $Overwrite) {
        return @{ Success = $false; Message = "Destination da ton tai va overwrite=false: $ReqDestination" }
    }
    $destParent = Split-Path -Parent $vd.CanonicalPath
    if (-not (Test-Path $destParent)) { New-Item -ItemType Directory -Path $destParent -Force | Out-Null }
    if (Test-Path -LiteralPath $vs.CanonicalPath -PathType Container) {
        Copy-Item -LiteralPath $vs.CanonicalPath -Destination $vd.CanonicalPath -Recurse -Force
    } else {
        Copy-Item -LiteralPath $vs.CanonicalPath -Destination $vd.CanonicalPath -Force
    }
    Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $ReqDestination
    return @{ Success = $true; Message = "Da copy: $ReqSource -> $ReqDestination" }
}

function Invoke-AiTeamMoveOrRenameImpactPending {
    <#
    Muc 5.3/VII - dung chung cho move_path va rename_path. Destination da ton tai ->
    deny (khong ho tro overwrite). 0 reference -> tu thuc hien ngay. Co reference ->
    tao pending operation (MEDIUM/HIGH), tra ve operation_id cho Product Owner.
    #>
    param($ProjectRoot, $HookScriptDir, $ActionName, $SourceRel, $DestinationRel)
    $vs = Get-AiTeamFullPathValidation -RawPath $SourceRel -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $true -RejectRootItself
    if (-not $vs.Allowed) { return @{ Success = $false; Message = "Source: $($vs.Reason)" } }
    $vd = Get-AiTeamFullPathValidation -RawPath $DestinationRel -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $false
    if (-not $vd.Allowed) { return @{ Success = $false; Message = "Destination: $($vd.Reason)" } }
    if (Test-Path -LiteralPath $vd.CanonicalPath) {
        return @{ Success = $false; Message = "move_path/rename_path khong ho tro overwrite trong v1.2.0 - destination da ton tai: $DestinationRel" }
    }

    $isDir = Test-Path -LiteralPath $vs.CanonicalPath -PathType Container
    $isHighValue = Test-AiTeamHighValuePath -RelativePath $SourceRel
    $scan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $SourceRel

    $risk = 'LOW'
    if ($isDir -or -not $scan.ScanOk -or $isHighValue -or $scan.Count -ge 4) { $risk = 'HIGH' }
    elseif ($scan.Count -ge 1) { $risk = 'MEDIUM' }

    if ($risk -eq 'LOW') {
        $destParent = Split-Path -Parent $vd.CanonicalPath
        if (-not (Test-Path $destParent)) { New-Item -ItemType Directory -Path $destParent -Force | Out-Null }
        Move-Item -LiteralPath $vs.CanonicalPath -Destination $vd.CanonicalPath -Force
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $SourceRel
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $DestinationRel
        $postScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $SourceRel
        $warn = ''
        if ($postScan.Count -gt 0) { $warn = " CANH BAO: con $($postScan.Count) tham chieu toi path cu, KHONG tu dong sua: $($postScan.ReferencingFiles -join ', ')" }
        return @{ Success = $true; Message = "Da $ActionName (0 reference, tu thuc hien): $SourceRel -> $DestinationRel.$warn" }
    }

    $operationId = [guid]::NewGuid().ToString()
    $sourceSnapshot = $null
    if ($isDir) {
        $sourceSnapshot = [PSCustomObject]@{ type = 'directory'; tree_manifest_sha256 = (Get-AiTeamTreeManifestHash -DirectoryPath $vs.CanonicalPath) }
    } else {
        $sourceSnapshot = [PSCustomObject]@{ type = 'file'; sha256 = (Get-AiTeamFileSha256 -Path $vs.CanonicalPath) }
    }
    $snapshot = [PSCustomObject]@{
        type = $ActionName
        source_path = $SourceRel.Replace('\', '/')
        source_is_directory = $isDir
        source_snapshot = $sourceSnapshot
        destination_path = $DestinationRel.Replace('\', '/')
        destination_must_be_absent = $true
    }
    $impactReportJson = ConvertTo-Json -InputObject @($scan.ReferencingFiles) -Depth 5 -Compress
    $impactHash = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($impactReportJson))).Replace('-', '').ToLowerInvariant()

    New-AiTeamPendingOperationRecord -ProjectRoot $ProjectRoot -OperationId $operationId -ActionName $ActionName `
        -Snapshot $snapshot -ImpactReportHash $impactHash -Risk $risk | Out-Null

    return @{
        Success = $true
        Message = "$ActionName can approval (risk=$risk, $($scan.Count) reference). Cho Product Owner: approve_$($ActionName.Replace('_path','')) -OperationId $operationId"
        Data = @{ operation_id = $operationId; risk = $risk; reference_count = $scan.Count; referencing_files = $scan.ReferencingFiles }
    }
}

function Invoke-AiTeamDeletePath {
    <# Muc 5 - 12 buoc + pending-operation cho MEDIUM/HIGH. #>
    param($ProjectRoot, $HookScriptDir, $ReqPath)
    if (-not $ReqPath) { return @{ Success = $false; Message = "Thieu 'path'" } }
    $v = Get-AiTeamFullPathValidation -RawPath $ReqPath -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $true -RejectRootItself -CheckHardlinkAds -AllowQuarantineInternal
    if (-not $v.Allowed) { return @{ Success = $false; Message = $v.Reason } }

    $isDir = Test-Path -LiteralPath $v.CanonicalPath -PathType Container
    $isHighValue = Test-AiTeamHighValuePath -RelativePath $ReqPath
    $scan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $ReqPath
    $risk = Get-AiTeamDeleteRisk -ReferenceCount $scan.Count -ScanOk $scan.ScanOk -IsDirectory $isDir -IsHighValue $isHighValue

    $operationId = [guid]::NewGuid().ToString()
    $impactReportJson = ConvertTo-Json -InputObject @($scan.ReferencingFiles) -Depth 5 -Compress
    $impactHash = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($impactReportJson))).Replace('-', '').ToLowerInvariant()

    $backup = New-AiTeamQuarantineBackup -ProjectRoot $ProjectRoot -TargetCanonicalPath $v.CanonicalPath -TargetRelativePath $ReqPath `
        -OperationId $operationId -Risk $risk -ImpactReport $scan.ReferencingFiles

    $snapshot = Get-AiTeamFreshDeleteSnapshot -CanonicalPath $v.CanonicalPath -RelativePath $ReqPath

    if ($risk -eq 'LOW') {
        if ($isDir) { Remove-Item -LiteralPath $v.CanonicalPath -Recurse -Force } else { Remove-Item -LiteralPath $v.CanonicalPath -Force }
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $ReqPath
        $postScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $ReqPath
        $warn = ''
        if ($postScan.Count -gt 0) { $warn = " CANH BAO: con $($postScan.Count) tham chieu con sot sau khi xoa." }
        return @{
            Success = $true
            Message = "Da xoa (LOW, tu dong): $ReqPath. Quarantine: $operationId.$warn"
            Data = @{ operation_id = $operationId; risk = $risk }
        }
    }

    # MEDIUM/HIGH: chi scan + quarantine + tao pending operation, KHONG xoa ngay.
    New-AiTeamPendingOperationRecord -ProjectRoot $ProjectRoot -OperationId $operationId -ActionName 'delete_path' `
        -Snapshot $snapshot -ImpactReportHash $impactHash -Risk $risk -QuarantineManifestHash $backup.ManifestHash | Out-Null

    return @{
        Success = $true
        Message = "delete_path can approval (risk=$risk, $($scan.Count) reference). Cho Product Owner: approve_delete -OperationId $operationId"
        Data = @{ operation_id = $operationId; risk = $risk; reference_count = $scan.Count; referencing_files = $scan.ReferencingFiles }
    }
}

function Invoke-AiTeamRestorePath {
    param($ProjectRoot, $HookScriptDir, $QuarantineId)
    if (-not $QuarantineId) { return @{ Success = $false; Message = "Thieu 'quarantine_id'" } }
    $opDir = Get-AiTeamOperationDir -ProjectRoot $ProjectRoot -OperationId $QuarantineId
    $manifestPath = Join-Path $opDir 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        return @{ Success = $false; Message = "Khong tim thay quarantine_id: $QuarantineId" }
    }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $manifestHash = Get-AiTeamFileSha256 -Path $manifestPath
    $originalRel = [string]$manifest.original_relative_path
    $payloadDir = Join-Path $opDir 'payload'

    $v = Get-AiTeamFullPathValidation -RawPath $originalRel -ProjectDir $ProjectRoot -HookScriptDir $HookScriptDir -MustExist $false -AllowQuarantineInternal
    if (-not $v.Allowed) { return @{ Success = $false; Message = "Vi tri goc khong hop le: $($v.Reason)" } }

    if (Test-Path -LiteralPath $v.CanonicalPath) {
        # Da ton tai file/thu muc moi tai vi tri goc - can approval truoc khi ghi de (muc 5 buoc 12).
        $currentHash = ''
        if (Test-Path -LiteralPath $v.CanonicalPath -PathType Leaf) { $currentHash = Get-AiTeamFileSha256 -Path $v.CanonicalPath }
        else { $currentHash = Get-AiTeamTreeManifestHash -DirectoryPath $v.CanonicalPath }

        $operationId = [guid]::NewGuid().ToString()
        $snapshot = [PSCustomObject]@{
            type = 'restore_overwrite'
            quarantine_manifest_hash = $manifestHash
            current_destination_sha256 = $currentHash
            restore_path = $originalRel.Replace('\', '/')
            quarantine_id = $QuarantineId
        }
        New-AiTeamPendingOperationRecord -ProjectRoot $ProjectRoot -OperationId $operationId -ActionName 'restore_overwrite' `
            -Snapshot $snapshot -Risk 'MEDIUM' -QuarantineManifestHash $manifestHash | Out-Null
        return @{
            Success = $true
            Message = "restore_path: vi tri goc da co du lieu moi, can approval truoc khi ghi de. Cho Product Owner: approve_restore_overwrite -OperationId $operationId"
            Data = @{ operation_id = $operationId }
        }
    }

    # Vi tri goc dang trong - restore truc tiep, xac minh SHA-256 tung entry.
    foreach ($entry in @($manifest.entries)) {
        $srcInPayload = Join-Path $payloadDir $entry.relative_in_tree.Replace('/', '\')
        $actualHash = Get-AiTeamFileSha256 -Path $srcInPayload
        if ($actualHash -ne $entry.sha256) {
            return @{ Success = $false; Message = "SHA-256 khong khop trong quarantine payload (khong ghi de): $($entry.relative_in_tree)" }
        }
    }
    $destParent = Split-Path -Parent $v.CanonicalPath
    if (-not (Test-Path $destParent)) { New-Item -ItemType Directory -Path $destParent -Force | Out-Null }
    if (@($manifest.entries).Count -gt 1 -or (Test-Path -LiteralPath $payloadDir -PathType Container -ErrorAction SilentlyContinue)) {
        $isSingleFile = (@($manifest.entries).Count -eq 1) -and ($manifest.entries[0].relative_in_tree -notmatch '/')
        if ($isSingleFile) {
            Copy-Item -LiteralPath (Join-Path $payloadDir $manifest.entries[0].relative_in_tree) -Destination $v.CanonicalPath -Force
        } else {
            Copy-Item -LiteralPath $payloadDir -Destination $v.CanonicalPath -Recurse -Force
        }
    }
    Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $originalRel
    return @{ Success = $true; Message = "Da restore: $originalRel tu quarantine $QuarantineId"; Data = @{ quarantine_id = $QuarantineId } }
}

# ---------------------------------------------------------------------------
# Approval flow (muc IX/X) - atomic single-consumer state machine + crash recovery
# ---------------------------------------------------------------------------
function Invoke-AiTeamApproveAction {
    param($ProjectRoot, $HookScriptDir, $ActionName, $OpId)
    if (-not $OpId) { return @{ Success = $false; Message = "Thieu -OperationId" } }
    $expectedActionMap = @{
        'approve_delete' = 'delete_path'
        'approve_restore_overwrite' = 'restore_overwrite'
        'approve_move_path' = 'move_path'
        'approve_rename_path' = 'rename_path'
    }
    if (-not $expectedActionMap.ContainsKey($ActionName)) {
        return @{ Success = $false; Message = "Action khong hop le: $ActionName" }
    }
    $expectedRecordAction = $expectedActionMap[$ActionName]

    $opDir = Get-AiTeamOperationDir -ProjectRoot $ProjectRoot -OperationId $OpId
    if (-not (Test-Path -LiteralPath $opDir)) {
        return @{ Success = $false; Message = "Khong tim thay operation_id (unknown operation): $OpId" }
    }
    $stateInfo = Get-AiTeamOperationStateFile -OperationDir $opDir

    if ($stateInfo.State -eq 'finalized' -or $stateInfo.State -eq 'failed') {
        return @{ Success = $false; Message = "Operation $OpId da $($stateInfo.State) - deny replay (single-use)" }
    }
    if ($stateInfo.State -eq 'none') {
        return @{ Success = $false; Message = "Khong tim thay state file cho operation_id: $OpId (unknown operation)" }
    }

    if ($stateInfo.State -eq 'processing') {
        return Invoke-AiTeamReconcileProcessing -ProjectRoot $ProjectRoot -HookScriptDir $HookScriptDir -OpDir $opDir -Record $stateInfo.Record -ExpectedRecordAction $expectedRecordAction
    }

    # State == pending -> claim bang atomic rename.
    if ([string]$stateInfo.Record.action -ne $expectedRecordAction) {
        return @{ Success = $false; Message = "operation_id thuoc action khac ('$($stateInfo.Record.action)'), khong khop '$ActionName'" }
    }
    $pendingPath = $stateInfo.Path
    $processingPath = Join-Path $opDir 'processing.json'
    try {
        Rename-Item -LiteralPath $pendingPath -NewName 'processing.json' -ErrorAction Stop
    } catch {
        # Rename that bai - process khac da claim truoc (concurrent approve) hoac da bi xu ly.
        return @{ Success = $false; Message = "Khong claim duoc operation (co the da duoc xu ly boi 1 lan goi khac gan nhu dong thoi): $OpId" }
    }
    $record = Get-Content -LiteralPath $processingPath -Raw -Encoding UTF8 | ConvertFrom-Json
    return Invoke-AiTeamRevalidateAndMutate -ProjectRoot $ProjectRoot -HookScriptDir $HookScriptDir -OpDir $opDir -Record $record
}

function Set-AiTeamOperationFinal {
    param([string]$OpDir, [string]$FromFile, [bool]$Success)
    $target = if ($Success) { 'finalized.json' } else { 'failed.json' }
    $fromPath = Join-Path $OpDir $FromFile
    if (Test-Path -LiteralPath $fromPath) {
        Rename-Item -LiteralPath $fromPath -NewName $target -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-AiTeamRevalidateAndMutate {
    <# Muc IX - TTL check, re-snapshot, re-impact-scan, mismatch -> failed. Sau do mutate + finalize. #>
    param($ProjectRoot, $HookScriptDir, $OpDir, $Record)

    $now = Get-Date
    $expiresAt = [datetime]$Record.expires_at
    if ($now -gt $expiresAt) {
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
        return @{ Success = $false; Message = "Pending operation da het han (TTL) - yeu cau scan lai tu dau: $($Record.operation_id)" }
    }

    $snapshot = $Record.snapshot
    if ($Record.action -eq 'delete_path') {
        $relPath = [string]$snapshot.path
        $canonicalPath = Join-Path $ProjectRoot $relPath.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $canonicalPath)) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Target khong con ton tai truoc khi mutate - yeu cau scan lai: $relPath" }
        }
        $fresh = Get-AiTeamFreshDeleteSnapshot -CanonicalPath $canonicalPath -RelativePath $relPath
        if (-not (Compare-AiTeamDeleteSnapshot -Stored $snapshot -Fresh $fresh)) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Snapshot target da thay doi tu luc scan (stale) - yeu cau scan lai: $relPath" }
        }
        $freshScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $relPath
        $freshImpactJson = ConvertTo-Json -InputObject @($freshScan.ReferencingFiles) -Depth 5 -Compress
        $freshImpactHash = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($freshImpactJson))).Replace('-', '').ToLowerInvariant()
        if ($freshImpactHash -ne [string]$Record.impact_report_hash) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Impact report da thay doi tu luc scan (stale) - yeu cau scan lai: $relPath" }
        }
        if ($fresh.type -eq 'directory') { Remove-Item -LiteralPath $canonicalPath -Recurse -Force } else { Remove-Item -LiteralPath $canonicalPath -Force }
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $relPath
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
        $postScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $relPath
        $warn = ''
        if ($postScan.Count -gt 0) { $warn = " CANH BAO: con $($postScan.Count) tham chieu con sot sau khi xoa." }
        return @{ Success = $true; Message = "Da xoa (sau approval): $relPath.$warn"; Data = @{ operation_id = $Record.operation_id } }
    }

    if ($Record.action -eq 'move_path' -or $Record.action -eq 'rename_path') {
        $sourceRel = [string]$snapshot.source_path
        $destRel = [string]$snapshot.destination_path
        $sourceCanonical = Join-Path $ProjectRoot $sourceRel.Replace('/', '\')
        $destCanonical = Join-Path $ProjectRoot $destRel.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $sourceCanonical)) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Source khong con ton tai truoc khi mutate - yeu cau scan lai: $sourceRel" }
        }
        if (Test-Path -LiteralPath $destCanonical) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Destination da xuat hien tu luc scan (stale) - yeu cau scan lai: $destRel" }
        }
        $freshHash = $null
        if ($snapshot.source_is_directory) { $freshHash = Get-AiTeamTreeManifestHash -DirectoryPath $sourceCanonical }
        else { $freshHash = Get-AiTeamFileSha256 -Path $sourceCanonical }
        $storedHash = if ($snapshot.source_is_directory) { $snapshot.source_snapshot.tree_manifest_sha256 } else { $snapshot.source_snapshot.sha256 }
        if ($freshHash -ne $storedHash) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Source snapshot da thay doi tu luc scan (stale) - yeu cau scan lai: $sourceRel" }
        }
        $freshScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $sourceRel
        $freshImpactJson = ConvertTo-Json -InputObject @($freshScan.ReferencingFiles) -Depth 5 -Compress
        $freshImpactHash = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($freshImpactJson))).Replace('-', '').ToLowerInvariant()
        if ($freshImpactHash -ne [string]$Record.impact_report_hash) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Impact report da thay doi tu luc scan (stale) - yeu cau scan lai: $sourceRel" }
        }
        $destParent = Split-Path -Parent $destCanonical
        if (-not (Test-Path $destParent)) { New-Item -ItemType Directory -Path $destParent -Force | Out-Null }
        Move-Item -LiteralPath $sourceCanonical -Destination $destCanonical -Force
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $sourceRel
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $destRel
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
        $postScan = Get-AiTeamReferenceScan -ProjectRoot $ProjectRoot -TargetRelativePath $sourceRel
        $warn = ''
        if ($postScan.Count -gt 0) { $warn = " CANH BAO: con $($postScan.Count) tham chieu toi path cu, KHONG tu dong sua." }
        return @{ Success = $true; Message = "Da $($Record.action) (sau approval): $sourceRel -> $destRel.$warn"; Data = @{ operation_id = $Record.operation_id } }
    }

    if ($Record.action -eq 'restore_overwrite') {
        $quarantineId = [string]$snapshot.quarantine_id
        $restoreRel = [string]$snapshot.restore_path
        $destCanonical = Join-Path $ProjectRoot $restoreRel.Replace('/', '\')
        $currentHash = $null
        if (Test-Path -LiteralPath $destCanonical -PathType Leaf) { $currentHash = Get-AiTeamFileSha256 -Path $destCanonical }
        elseif (Test-Path -LiteralPath $destCanonical -PathType Container) { $currentHash = Get-AiTeamTreeManifestHash -DirectoryPath $destCanonical }
        if ($currentHash -ne [string]$snapshot.current_destination_sha256) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Destination da thay doi tu luc scan (stale) - yeu cau scan lai: $restoreRel" }
        }
        $opDirQuarantine = Get-AiTeamOperationDir -ProjectRoot $ProjectRoot -OperationId $quarantineId
        $manifestPath = Join-Path $opDirQuarantine 'manifest.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $payloadDir = Join-Path $opDirQuarantine 'payload'
        foreach ($entry in @($manifest.entries)) {
            $srcInPayload = Join-Path $payloadDir $entry.relative_in_tree.Replace('/', '\')
            if ((Get-AiTeamFileSha256 -Path $srcInPayload) -ne $entry.sha256) {
                Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
                return @{ Success = $false; Message = "SHA-256 quarantine payload khong khop - khong ghi de: $($entry.relative_in_tree)" }
            }
        }
        if (Test-Path -LiteralPath $destCanonical) { Remove-Item -LiteralPath $destCanonical -Recurse -Force }
        $isSingleFile = (@($manifest.entries).Count -eq 1) -and ($manifest.entries[0].relative_in_tree -notmatch '/')
        if ($isSingleFile) {
            Copy-Item -LiteralPath (Join-Path $payloadDir $manifest.entries[0].relative_in_tree) -Destination $destCanonical -Force
        } else {
            Copy-Item -LiteralPath $payloadDir -Destination $destCanonical -Recurse -Force
        }
        Add-AiTeamGraphifyDirtyFile -ProjectRoot $ProjectRoot -RelativePath $restoreRel
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
        return @{ Success = $true; Message = "Da restore-overwrite: $restoreRel"; Data = @{ operation_id = $Record.operation_id } }
    }

    Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
    return @{ Success = $false; Message = "Action khong xac dinh trong pending record: $($Record.action)" }
}

function Invoke-AiTeamReconcileProcessing {
    <#
    Muc X - crash recovery. processing.json ton tai nhung chua finalized/failed ->
    khong retry mu quang, tu xac dinh trang thai TARGET truoc khi quyet dinh.
    #>
    param($ProjectRoot, $HookScriptDir, $OpDir, $Record, $ExpectedRecordAction)

    if ([string]$Record.action -ne $ExpectedRecordAction) {
        return @{ Success = $false; Message = "operation_id thuoc action khac ('$($Record.action))', khong khop tham so -Action" }
    }
    $snapshot = $Record.snapshot

    if ($Record.action -eq 'delete_path') {
        $relPath = [string]$snapshot.path
        $canonicalPath = Join-Path $ProjectRoot $relPath.Replace('/', '\')
        $targetGone = -not (Test-Path -LiteralPath $canonicalPath)
        if ($targetGone) {
            # Da xoa xong truoc khi crash - kiem tra quarantine hash de xac nhan, finalize, KHONG xoa lai.
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
            return @{ Success = $true; Message = "Crash-recovery: delete_path da hoan tat truoc do (target khong con) - finalize, khong xoa lai: $relPath" }
        }
        $fresh = Get-AiTeamFreshDeleteSnapshot -CanonicalPath $canonicalPath -RelativePath $relPath
        if (Compare-AiTeamDeleteSnapshot -Stored $snapshot -Fresh $fresh) {
            # Chua xoa - an toan revalidate roi thuc hien 1 lan.
            return Invoke-AiTeamRevalidateAndMutate -ProjectRoot $ProjectRoot -HookScriptDir $HookScriptDir -OpDir $OpDir -Record $Record
        }
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
        return @{ Success = $false; Message = "Crash-recovery: trang thai target khong xac dinh ro rang (khac snapshot ban dau nhung van ton tai) - fail-closed, can Product Owner xem xet thu cong: $relPath" }
    }

    if ($Record.action -eq 'move_path' -or $Record.action -eq 'rename_path') {
        $sourceRel = [string]$snapshot.source_path
        $destRel = [string]$snapshot.destination_path
        $sourceCanonical = Join-Path $ProjectRoot $sourceRel.Replace('/', '\')
        $destCanonical = Join-Path $ProjectRoot $destRel.Replace('/', '\')
        $sourceGone = -not (Test-Path -LiteralPath $sourceCanonical)
        $destPresent = Test-Path -LiteralPath $destCanonical
        if ($sourceGone -and $destPresent) {
            $destHash = $null
            if ($snapshot.source_is_directory) { $destHash = Get-AiTeamTreeManifestHash -DirectoryPath $destCanonical }
            else { $destHash = Get-AiTeamFileSha256 -Path $destCanonical }
            $storedHash = if ($snapshot.source_is_directory) { $snapshot.source_snapshot.tree_manifest_sha256 } else { $snapshot.source_snapshot.sha256 }
            if ($destHash -eq $storedHash) {
                Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
                return @{ Success = $true; Message = "Crash-recovery: $($Record.action) da hoan tat truoc do - finalize, khong lam lai: $sourceRel -> $destRel" }
            }
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
            return @{ Success = $false; Message = "Crash-recovery: destination ton tai nhung noi dung khong khop snapshot mong doi - fail-closed, can Product Owner xem xet thu cong" }
        }
        if ((-not $sourceGone) -and (-not $destPresent)) {
            return Invoke-AiTeamRevalidateAndMutate -ProjectRoot $ProjectRoot -HookScriptDir $HookScriptDir -OpDir $OpDir -Record $Record
        }
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
        return @{ Success = $false; Message = "Crash-recovery: trang thai source/destination khong xac dinh ro rang - fail-closed, can Product Owner xem xet thu cong" }
    }

    if ($Record.action -eq 'restore_overwrite') {
        $restoreRel = [string]$snapshot.restore_path
        $destCanonical = Join-Path $ProjectRoot $restoreRel.Replace('/', '\')
        $quarantineId = [string]$snapshot.quarantine_id
        $opDirQuarantine = Get-AiTeamOperationDir -ProjectRoot $ProjectRoot -OperationId $quarantineId
        $manifestPath = Join-Path $opDirQuarantine 'manifest.json'
        $quarantineHash = $null
        if (Test-Path -LiteralPath $manifestPath) {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if (@($manifest.entries).Count -eq 1) { $quarantineHash = $manifest.entries[0].sha256 }
        }
        $currentHash = $null
        if (Test-Path -LiteralPath $destCanonical -PathType Leaf) { $currentHash = Get-AiTeamFileSha256 -Path $destCanonical }
        elseif (Test-Path -LiteralPath $destCanonical -PathType Container) { $currentHash = Get-AiTeamTreeManifestHash -DirectoryPath $destCanonical }

        if ($quarantineHash -and $currentHash -eq $quarantineHash) {
            Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $true
            return @{ Success = $true; Message = "Crash-recovery: restore_overwrite da hoan tat truoc do - finalize: $restoreRel" }
        }
        if ($currentHash -eq [string]$snapshot.current_destination_sha256) {
            return Invoke-AiTeamRevalidateAndMutate -ProjectRoot $ProjectRoot -HookScriptDir $HookScriptDir -OpDir $OpDir -Record $Record
        }
        Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
        return @{ Success = $false; Message = "Crash-recovery: destination khong khop ca truoc lan sau restore - fail-closed, can Product Owner xem xet thu cong: $restoreRel" }
    }

    Set-AiTeamOperationFinal -OpDir $OpDir -FromFile 'processing.json' -Success $false
    return @{ Success = $false; Message = "Action khong xac dinh trong processing record: $($Record.action)" }
}

# ---------------------------------------------------------------------------
# Main dispatch
# ---------------------------------------------------------------------------
if ($env:AI_TEAM_AUTOPILOT_PROFILE -ne 'controlled-autopilot') {
    Write-ResultJson -Success $false -Message 'AI_TEAM_AUTOPILOT_PROFILE khong o che do controlled-autopilot - script nay khong duoc phep chay'
}

$projectDir = $null
try {
    $projectDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $consistency = Test-AiTeamProjectRootConsistency -HookScriptDir $PSScriptRoot -ProjectDir $projectDir
    if (-not $consistency.Ok) {
        Write-ResultJson -Success $false -Message "Project root khong hop le - fail-closed: $($consistency.Reason)"
    }
    $root = $consistency.RegisteredRoot

    if ($RequestFile) {
        $requestDir = Join-Path $root '.ai-team\autopilot-requests'
        $requestFullPath = [System.IO.Path]::GetFullPath($RequestFile)
        $containment = Test-AiTeamPathContainment -CandidatePath $requestFullPath -RootPath $requestDir
        if (-not $containment.Contained -or -not (Test-Path -LiteralPath $requestFullPath -PathType Leaf)) {
            Write-AiTeamAutopilotAuditLog -ProjectDir $root -ActionName 'dispatch' -Outcome 'deny' -Detail "RequestFile khong hop le: $RequestFile"
            Write-ResultJson -Success $false -Message "RequestFile khong hop le hoac khong ton tai: $RequestFile"
        }
        $req = Get-Content -LiteralPath $requestFullPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $reqAction = [string]$req.action

        $knownDataActions = @('create_directory', 'copy_path', 'move_path', 'rename_path', 'delete_path', 'restore_path')
        if ($reqAction -notin $knownDataActions) {
            Write-AiTeamAutopilotAuditLog -ProjectDir $root -ActionName $reqAction -Outcome 'deny' -Detail 'action khong hop le hoac la approve_* trong RequestFile JSON (deny truoc dispatch)'
            Write-ResultJson -Success $false -ActionName $reqAction -Message "Action khong hop le trong RequestFile (approve_* khong duoc phep xuat hien o day): '$reqAction'"
        }

        $result = $null
        switch ($reqAction) {
            'create_directory' { $result = Invoke-AiTeamCreateDirectory -ProjectRoot $root -HookScriptDir $PSScriptRoot -ReqPath ([string]$req.path) }
            'copy_path' { $result = Invoke-AiTeamCopyPath -ProjectRoot $root -HookScriptDir $PSScriptRoot -ReqSource ([string]$req.source) -ReqDestination ([string]$req.destination) -Overwrite ([bool]$req.overwrite) }
            'move_path' { $result = Invoke-AiTeamMoveOrRenameImpactPending -ProjectRoot $root -HookScriptDir $PSScriptRoot -ActionName 'move_path' -SourceRel ([string]$req.source) -DestinationRel ([string]$req.destination) }
            'rename_path' {
                $newName = [string]$req.new_name
                if ($newName -match '[\\/]' -or $newName -match '\.\.') {
                    $result = @{ Success = $false; Message = "new_name khong hop le (chua '/'/'\\'/'..'): $newName" }
                } else {
                    $parentRel = Split-Path -Parent ([string]$req.path)
                    $destRel = if ($parentRel) { Join-Path $parentRel $newName } else { $newName }
                    $result = Invoke-AiTeamMoveOrRenameImpactPending -ProjectRoot $root -HookScriptDir $PSScriptRoot -ActionName 'rename_path' -SourceRel ([string]$req.path) -DestinationRel $destRel
                }
            }
            'delete_path' { $result = Invoke-AiTeamDeletePath -ProjectRoot $root -HookScriptDir $PSScriptRoot -ReqPath ([string]$req.path) }
            'restore_path' { $result = Invoke-AiTeamRestorePath -ProjectRoot $root -HookScriptDir $PSScriptRoot -QuarantineId ([string]$req.quarantine_id) }
        }

        $outcome = if ($result.Success) { 'allow' } else { 'deny' }
        Write-AiTeamAutopilotAuditLog -ProjectDir $root -ActionName $reqAction -Outcome $outcome -Detail $result.Message
        Write-ResultJson -Success $result.Success -ActionName $reqAction -Message $result.Message -Data $result.Data
    }
    elseif ($Action -and $OperationId) {
        $knownApproveActions = @('approve_delete', 'approve_restore_overwrite', 'approve_move_path', 'approve_rename_path')
        if ($Action -notin $knownApproveActions) {
            Write-ResultJson -Success $false -ActionName $Action -Message "Action khong hop le: $Action"
        }
        $result = Invoke-AiTeamApproveAction -ProjectRoot $root -HookScriptDir $PSScriptRoot -ActionName $Action -OpId $OperationId
        $outcome = if ($result.Success) { 'allow' } else { 'deny' }
        Write-AiTeamAutopilotAuditLog -ProjectDir $root -ActionName $Action -Outcome $outcome -Detail $result.Message
        Write-ResultJson -Success $result.Success -ActionName $Action -Message $result.Message -Data $result.Data
    }
    else {
        Write-ResultJson -Success $false -Message 'Phai truyen -RequestFile HOAC ca -Action va -OperationId'
    }
}
catch {
    Write-AiTeamGuardErrorLog -ProjectDir $projectDir -Message ("Loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Write-ResultJson -Success $false -Message "Loi noi bo (fail-closed): $($_.Exception.Message)"
}
