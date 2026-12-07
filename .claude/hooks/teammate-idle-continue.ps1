<#
ai-team-framework:generated

TeammateIdle hook - khi mot teammate sap chuyen sang idle, kiem tra task state cua
team tren dia xem con task pending/in_progress do CHINH teammate nay so huu (owner ==
teammate_name) hay khong; neu co, chan idle (exit 2 + stderr) de teammate tiep tuc lam
xong viec cua minh. Co gioi han so lan chan lien tiep (retry limit) de tranh vong lap
idle vo han.

Input JSON payload (schema TeammateIdle da xac nhan qua tai lieu Claude Code hien
hanh):
  { "session_id", "cwd", "hook_event_name": "TeammateIdle",
    "teammate_name", "team_name" (deprecated) }

KHONG dung "agent_type" lam danh tinh teammate (khong nam trong schema TeammateIdle da
cong bo). So khop owner cua task voi "teammate_name", khong phai agent type/role.

"team_name" DA DEPRECATED (tai lieu Claude Code: "team_name field ... carries the
session-derived name and is deprecated"). Viec doc field nay duoc CO LAP trong ham
Resolve-TeamTaskDir - uu tien dung neu co mat va thu muc tuong ung ton tai, nguoc lai
(hoac khong co) suy ra tu session_id theo co che session-derived hien tai ("session-" +
8 ky tu dau session_id).

TASK STORAGE LAYOUT - RUNTIME-DEPENDENT, DA XAC NHAN THUC NGHIEM (khong con la gia
thuyet): qua Agent Team smoke test round 2 (session "session-6f1a74c6", 2026-07),
Claude Code runtime luu MOI task thanh 1 file JSON RIENG BIET:
    ~/.claude/tasks/<team-name>/<task-id>.json
vi du da quan sat: "1.json", "6.json", moi file la 1 object task voi (it nhat) cac
field: id, subject, description, owner, status, blocks, blockedBy. Thu muc con co 2
file dieu khien KHONG phai task: ".lock" va ".highwatermark" - hook nay tu dong loai
2 file do vi chung khong khop pattern "*.json".

Lan smoke test do KHONG quan sat thay file tong hop "~/.claude/tasks/<team-name>/
tasks.json" - hook nay VAN giu logic doc file tong hop do (neu co mat VA khong co file
per-task nao trong thu muc) chi de tuong thich nguoc phong truong hop mot phien ban/
cau hinh runtime khac tao ra layout do; day KHONG phai layout da duoc quan sat truc
tiep. Uu tien tuyet doi cho layout per-task da quan sat duoc.

Output:
  - Cho idle: exit 0, khong in gi ra stdout.
  - Chan idle (yeu cau tiep tuc lam viec): ghi ly do ra STDERR, exit 2. KHONG dung
    {"continue": false} - field nay lam DUNG HAN teammate (giong Stop hook), khac hoan
    toan muc dich "chan viec idle LAN NAY, teammate van tiep tuc lam viec binh
    thuong" ma hook nay huong toi.

Retry limit: moi (session_id, teammate_name) chi bi chan idle toi da $RetryLimit lan
LIEN TIEP cho CUNG mot "fingerprint" trang thai task (danh sach task id dang
pending/in_progress thuoc teammate do, da sap xep on dinh - khong phu thuoc thu tu doc
file/timestamp/duong dan). Neu fingerprint doi (co task moi, hoac task cu da xong) thi
counter duoc RESET. Dat gioi han => FAIL-OPEN (cho idle), ghi log canh bao, khong tiep
tuc chan vo han.

Fail mode (phan biet ro cac truong hop, khong fail-closed vo han khi khong doc duoc
state - luon uu tien FAIL-OPEN cho nhanh nay vi day la lop ho tro best-effort, khong
phai co che chinh):
  - Thieu teammate_name trong payload => fail-open.
  - Khong xac dinh duoc thu muc task cua team (thieu ca team_name lan session_id hop
    le) => fail-open.
  - Thu muc task khong ton tai tren dia => fail-open.
  - Thu muc ton tai nhung khong co file task hop le nao (rong, hoac chi co
    .lock/.highwatermark) => allow (hop le: co the chua co task nao duoc tao).
  - Tung file task JSON malformed hoac thieu field bat buoc (id/status) => file do bi
    BO QUA (khong suy doan gia tri), ghi log ro qua hook-errors.log kem TEN FILE (khong
    dump noi dung), CAC FILE HOP LE KHAC van duoc xu ly binh thuong.
  - Teammate khong co task pending/in_progress nao (owner khop nhung da completed, hoac
    khong co task nao thuoc teammate) => allow.
  - Payload JSON malformed hoac loi khong luong truoc duoc khac => fail-open, ghi vao
    hook-errors.log.
  Team Lead van la nguoi chiu trach nhiem chinh kiem tra TaskList truoc khi coi mot
  teammate la xong viec.
#>

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_hook-common.ps1')

$HookName = 'teammate-idle-continue'
$RetryLimit = 3

function Resolve-TeamTaskDir {
    <#
    Xac dinh THU MUC task cua team (khong phai duong dan 1 file cu the - xem ghi chu
    "TASK STORAGE LAYOUT" o dau file). Uu tien "team_name" tu payload NEU co mat va
    thu muc tuong ung ton tai (field DEPRECATED). Fallback: suy ra tu session_id
    ("session-" + 8 ky tu dau). Tra ve $null neu khong co ung vien nao dung duoc.
    #>
    param([string]$TeamName, [string]$SessionId)
    $candidates = @()
    if ($TeamName) { $candidates += $TeamName }
    if ($SessionId -and $SessionId.Length -ge 8) { $candidates += ("session-" + $SessionId.Substring(0, 8)) }
    if ($candidates.Count -eq 0) { return $null }

    foreach ($name in $candidates) {
        $p = Join-Path $env:USERPROFILE ".claude\tasks\$name"
        if (Test-Path $p -PathType Container) { return $p }
    }
    # Khong co ung vien nao ton tai tren dia - tra ve duong dan best-guess dau tien de
    # phia goi log ro duong dan da thu, van fail-open vi Test-Path se that bai.
    return (Join-Path $env:USERPROFILE ".claude\tasks\$($candidates[0])")
}

function Test-TaskRecordValid {
    <#
    Kiem tra 1 object task da parse tu JSON co du field BAT BUOC (id, status) khong -
    KHONG suy doan gia tri neu thieu. "owner" KHONG bat buoc (task pending chua duoc
    claim hop le khong co owner). "subject" chi dung de log, khong bat buoc.
    #>
    param($TaskObj)
    if (-not $TaskObj) { return $false }
    $hasId = $TaskObj.PSObject.Properties['id'] -and -not [string]::IsNullOrWhiteSpace([string]$TaskObj.id)
    $hasStatus = $TaskObj.PSObject.Properties['status'] -and -not [string]::IsNullOrWhiteSpace([string]$TaskObj.status)
    return ($hasId -and $hasStatus)
}

function ConvertTo-SanitizedTask {
    param($TaskObj)
    $ownerVal = ''
    if ($TaskObj.PSObject.Properties['owner'] -and $TaskObj.owner) { $ownerVal = [string]$TaskObj.owner }
    $subjectVal = ''
    if ($TaskObj.PSObject.Properties['subject']) { $subjectVal = [string]$TaskObj.subject }
    return [PSCustomObject]@{
        id      = [string]$TaskObj.id
        owner   = $ownerVal
        status  = [string]$TaskObj.status
        subject = $subjectVal
    }
}

function Get-TeamTasks {
    <#
    Doc danh sach task tu thu muc team ($TeamDir). Uu tien layout PER-TASK (moi file
    "<id>.json" la 1 task) - "tasks.json" duoc LOAI RIENG khoi vong lap per-task de
    KHONG bao gio bi doc nham nhu 1 ban ghi task rieng le. Chi khi KHONG co file
    per-task nao nhung "tasks.json" ton tai, moi fallback doc no nhu file tong hop (1
    lan duy nhat - khong doc lai "tasks.json" o ca 2 nhanh).

    Ham nay CHI quet dung $TeamDir (thu muc task cua Claude Code duoi
    ~/.claude/tasks/<team-name>/) - khong dong den .ai-team/reports/ (retry-state hay
    bat ky file report nao cua framework).

    Tra ve PSCustomObject: DirExists (bool), Source ('per-task'|'aggregate'|'none'),
    Tasks (array cac @{id;owner;status;subject} da parse hop le - file/entry thieu
    field bat buoc bi bo qua va ghi log rieng, khong lam mat cac task hop le khac).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookName,
        [Parameter(Mandatory = $true)][string]$TeamDir
    )

    $result = [PSCustomObject]@{ DirExists = $false; Source = 'none'; Tasks = @() }
    if (-not (Test-Path $TeamDir -PathType Container)) { return $result }
    $result.DirExists = $true

    $jsonFiles = @(Get-ChildItem -Path $TeamDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
    $perTaskFiles = @($jsonFiles | Where-Object { $_.Name -ne 'tasks.json' })
    $aggregateFile = $jsonFiles | Where-Object { $_.Name -eq 'tasks.json' } | Select-Object -First 1

    $tasks = @()

    if ($perTaskFiles.Count -gt 0) {
        $result.Source = 'per-task'
        foreach ($f in $perTaskFiles) {
            try {
                $raw = Get-Content $f.FullName -Raw -Encoding UTF8
                if ([string]::IsNullOrWhiteSpace($raw)) {
                    Write-HookErrorLog -ProjectDir $ProjectDir -HookName $HookName -Message "Task file rong, bo qua: $($f.Name)"
                    continue
                }
                $obj = $raw | ConvertFrom-Json
            } catch {
                Write-HookErrorLog -ProjectDir $ProjectDir -HookName $HookName -Message "Task file malformed, bo qua: $($f.Name) ($($_.Exception.Message))"
                continue
            }

            if (-not (Test-TaskRecordValid -TaskObj $obj)) {
                Write-HookErrorLog -ProjectDir $ProjectDir -HookName $HookName -Message "Task file thieu field bat buoc (id/status), bo qua: $($f.Name)"
                continue
            }

            $tasks += (ConvertTo-SanitizedTask -TaskObj $obj)
        }
    }
    elseif ($aggregateFile) {
        $result.Source = 'aggregate'
        try {
            $raw = Get-Content $aggregateFile.FullName -Raw -Encoding UTF8
            $aggData = $null
            if (-not [string]::IsNullOrWhiteSpace($raw)) { $aggData = $raw | ConvertFrom-Json }
            $rawTasks = @()
            if ($aggData) {
                if ($aggData.tasks) { $rawTasks = @($aggData.tasks) } else { $rawTasks = @($aggData) }
            }
            foreach ($obj in $rawTasks) {
                if (-not (Test-TaskRecordValid -TaskObj $obj)) {
                    Write-HookErrorLog -ProjectDir $ProjectDir -HookName $HookName -Message "Task trong tasks.json (aggregate) thieu field bat buoc (id/status), bo qua."
                    continue
                }
                $tasks += (ConvertTo-SanitizedTask -TaskObj $obj)
            }
        } catch {
            Write-HookErrorLog -ProjectDir $ProjectDir -HookName $HookName -Message "Loi parse tasks.json (aggregate): $($_.Exception.Message)"
        }
    }

    $result.Tasks = $tasks
    return $result
}

function Get-RetryStatePath {
    param([Parameter(Mandatory = $true)][string]$ProjectDir)
    return (Join-Path (Get-AiTeamReportsDir -ProjectDir $ProjectDir) 'teammate-idle-retry-state.json')
}

function Get-RetryState {
    param([Parameter(Mandatory = $true)][string]$ProjectDir)
    $path = Get-RetryStatePath -ProjectDir $ProjectDir
    if (-not (Test-Path $path)) { return @{} }
    try {
        $raw = Get-Content $path -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return @{} }
        $obj = $raw | ConvertFrom-Json
        $ht = @{}
        if ($obj.PSObject) {
            foreach ($p in $obj.PSObject.Properties) { $ht[$p.Name] = $p.Value }
        }
        return $ht
    } catch { return @{} }
}

function Save-RetryState {
    <#
    TEMP-FILE REPLACEMENT STRATEGY (khong phai "atomic write" tuyet doi): ghi noi dung
    ra file TAM (ten duy nhat, GUID) roi Move-Item -Force de thay the file that. Muc
    dich la giam rui ro de lai JSON do dang/hong neu tien trinh bi ngat GIUA LUC GHI
    file tam. Day KHONG phai bao dam atomic tren moi phien ban Windows/PowerShell -
    Move-Item -Force khi file dich da ton tai thuong thuc hien xoa-roi-di-chuyen o tang
    OS/filesystem, van co mot khoang thoi gian rat ngan giua 2 buoc do; khong dua ra cam
    ket tuyet doi khong co "race window" nao. File TAM luon duoc don trong finally neu
    Move-Item that bai. Doc (Get-RetryState) van fail-safe rieng (tra ve @{} neu parse
    loi) neu vi ly do nao do van gap file hong tu truoc.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectDir, [Parameter(Mandatory = $true)]$State)
    $tempPath = $null
    try {
        $path = Get-RetryStatePath -ProjectDir $ProjectDir
        $tempPath = "$path.tmp$([guid]::NewGuid().ToString('N'))"
        ($State | ConvertTo-Json -Depth 6) | Set-Content -Path $tempPath -Encoding UTF8
        Move-Item -Path $tempPath -Destination $path -Force
        $tempPath = $null
    } catch {
    } finally {
        if ($tempPath -and (Test-Path $tempPath)) { Remove-Item -Path $tempPath -Force -ErrorAction SilentlyContinue }
    }
}

$projectDir = $null
$teammateName = $null
$sessionId = $null

try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Allow-Silent; return }

    $payload = $raw | ConvertFrom-Json
    $projectDir = [string]$payload.cwd
    $teammateName = [string]$payload.teammate_name
    $sessionId = [string]$payload.session_id
    $teamName = [string]$payload.team_name

    Write-HookDiagnosticLog -ProjectDir $projectDir -HookName $HookName -RawPayload $raw

    if (-not $teammateName) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'fail-open' -Reason 'Thieu teammate_name trong payload, khong the tra cuu task state.'
        Allow-Silent; return
    }

    $teamDir = Resolve-TeamTaskDir -TeamName $teamName -SessionId $sessionId
    if (-not $teamDir) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'fail-open' -Reason 'Khong xac dinh duoc thu muc task cua team (thieu ca team_name va session_id hop le).'
        Allow-Silent; return
    }

    $taskInfo = Get-TeamTasks -ProjectDir $projectDir -HookName $HookName -TeamDir $teamDir

    if (-not $taskInfo.DirExists) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'fail-open' -Reason "Khong tim thay thu muc task cua team tai '$teamDir'."
        Allow-Silent; return
    }

    if ($taskInfo.Tasks.Count -eq 0) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'allow' -Reason "Thu muc task ton tai (nguon: $($taskInfo.Source)) nhung khong co task hop le nao doc duoc."
        Allow-Silent; return
    }

    $ownTasks = @($taskInfo.Tasks | Where-Object {
        ($_.status -eq 'pending' -or $_.status -eq 'in_progress') -and
        [string]::Equals($_.owner, $teammateName, [System.StringComparison]::Ordinal)
    })

    if ($ownTasks.Count -eq 0) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'allow' -Reason 'Khong con task pending/in_progress thuoc teammate nay.'
        Allow-Silent; return
    }

    $fingerprint = ((@($ownTasks | ForEach-Object { $_.id })) | Sort-Object) -join ','

    $stateKey = "$sessionId|$teammateName"
    $state = Get-RetryState -ProjectDir $projectDir
    $count = 0
    if ($state.ContainsKey($stateKey)) {
        $entry = $state[$stateKey]
        if ($entry -and [string]::Equals([string]$entry.fingerprint, $fingerprint, [System.StringComparison]::Ordinal)) {
            $count = [int]$entry.count
        }
    }

    if ($count -ge $RetryLimit) {
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'fail-open' -RetryCount $count -Reason "Da dat gioi han retry ($RetryLimit lan) cho cung trang thai task - cho idle de tranh vong lap vo han."
        Allow-Silent; return
    }

    $count = $count + 1
    $state[$stateKey] = @{ fingerprint = $fingerprint; count = $count; updated_at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
    Save-RetryState -ProjectDir $projectDir -State $state

    $taskIdList = ($ownTasks | ForEach-Object { $_.id }) -join ', '
    $reason = "Teammate '$teammateName' con $($ownTasks.Count) task (pending/in_progress) thuoc chinh minh chua hoan thanh: $taskIdList. Hay tiep tuc lam viec truoc khi idle."
    Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TeammateIdle' -TeammateName $teammateName -Action 'block' -RetryCount $count -Reason $reason
    Deny-WithStderr -Reason $reason
}
catch {
    Write-HookErrorLog -ProjectDir $projectDir -HookName $HookName -Message ("Loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Allow-Silent
}
