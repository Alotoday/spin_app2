<#
ai-team-framework:generated

Thu vien dung chung cho Project-Scoped Safe Autopilot (v1.2.0) - Gate 2 APPROVED,
Gate 3 OPEN theo chi thi trien khai cua Product Owner. Dot-source tu moi hook/script
can validate path trong project root bang:
    . (Join-Path $PSScriptRoot 'project-root-lib.ps1')

Khong phai mot hook doc lap - khong duoc khai bao rieng trong settings.json.template.

Ham loi (T1): doc/xac nhan project root da dang ky, canonicalize path, containment
check chinh xac (khong StartsWith don gian), xu ly destination chua ton tai, phat hien
symlink/junction/reparse point/hardlink/NTFS ADS. Dung chung boi:
  - control-plane-guard.ps1 (native Write/Edit)
  - project-file-guard.ps1  (6 structured action + 4 approve_* action)

Tuong thich Windows PowerShell 5.1 (khong dung ternary, null-coalescing, class).
#>

$script:AiTeamSecretPathPatterns = '\.env(\..+)?$|\.pem$|\.key$|id_rsa|credential|keystore|service-account.*\.json|\.p12$|\.jks$'

function Get-AiTeamAutopilotProfile {
    <#
    Doc bien moi truong AI_TEAM_AUTOPILOT_PROFILE. Mac dinh 'interactive' (hanh vi
    v1.1.0, khong doi) neu khong dat hoac dat gia tri khac 'controlled-autopilot'.
    day la co che opt-in bat buoc theo muc XII chi thi trien khai.
    #>
    $val = $env:AI_TEAM_AUTOPILOT_PROFILE
    if ($val -eq 'controlled-autopilot') { return 'controlled-autopilot' }
    return 'interactive'
}

function ConvertTo-AiTeamCanonicalDirPath {
    <# Chuan hoa 1 duong dan thu muc: full path tuyet doi, khong dau '\' cuoi (tru root o dia, vd 'C:\'). #>
    param([Parameter(Mandatory = $true)][string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    if ($full.Length -gt 3 -and $full.EndsWith('\')) { $full = $full.TrimEnd('\') }
    return $full
}

function Get-AiTeamRegisteredProjectRoot {
    <#
    Doc env.AI_TEAM_PROJECT_ROOT tu .claude/settings.json cua ProjectDir. KHONG BAO GIO
    lay project root tu request/cwd/shell input (muc 3.0 CHOT) - day la NGUON DUY NHAT
    hop le. Tra ve $null neu thieu/rong/khong doc duoc/khong resolve duoc thanh duong
    dan ton tai that.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectDir)
    try {
        $settingsPath = Join-Path $ProjectDir '.claude\settings.json'
        if (-not (Test-Path $settingsPath)) { return $null }
        $settings = Get-Content $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $root = [string]$settings.env.AI_TEAM_PROJECT_ROOT
        if ([string]::IsNullOrWhiteSpace($root)) { return $null }
        if (-not (Test-Path -Path $root -PathType Container)) { return $null }
        return (ConvertTo-AiTeamCanonicalDirPath -Path $root)
    } catch {
        return $null
    }
}

function Test-AiTeamProjectRootConsistency {
    <#
    Muc 3.0 CHOT - self-consistency check: hook tu tinh "expected root" doc lap tu VI
    TRI VAT LY cua chinh script hook dang chay ($HookScriptDir = $PSScriptRoot cua
    SCRIPT GOI, truyen vao tham so - KHONG doc $PSScriptRoot ben trong thu vien nay vi
    do la thu muc cua chinh file lib), so khop voi gia tri da dang ky trong
    settings.json. Lech hoac thieu -> fail-closed (tra ve Ok=$false).

    $HookScriptDir dang '<project_root>\.claude\hooks' -> expected root la 2 cap tren.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$HookScriptDir,
        [Parameter(Mandatory = $true)][string]$ProjectDir
    )
    $registeredRoot = Get-AiTeamRegisteredProjectRoot -ProjectDir $ProjectDir
    if (-not $registeredRoot) {
        return @{ Ok = $false; Reason = 'AI_TEAM_PROJECT_ROOT chua dang ky hoac khong hop le trong .claude/settings.json'; RegisteredRoot = $null }
    }
    try {
        $expectedRoot = ConvertTo-AiTeamCanonicalDirPath -Path (Join-Path $HookScriptDir '..\..')
    } catch {
        return @{ Ok = $false; Reason = 'Khong tinh duoc expected root tu vi tri hook script'; RegisteredRoot = $registeredRoot }
    }
    if (-not [string]::Equals($expectedRoot, $registeredRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        return @{
            Ok = $false
            Reason = "Registered project root ('$registeredRoot') KHONG khop vi tri thuc te cua project ('$expectedRoot') - co the settings.json bi copy sang project khac"
            RegisteredRoot = $registeredRoot
        }
    }
    return @{ Ok = $true; Reason = 'ok'; RegisteredRoot = $registeredRoot }
}

function Test-AiTeamPathContainment {
    <#
    Muc 3.2 CHOT - containment boundary chinh xac. KHONG dung StartsWith(root) don
    gian (lo hong prefix collision: "C:\project-other" bat dau bang "C:\project").
    Candidate hop le CHI khi Equals(root) HOAC StartsWith(root + separator), ca hai
    deu OrdinalIgnoreCase. RejectRootItself: dung cho delete/move/rename - candidate
    == root cung bi reject (khong duoc xoa/di chuyen/doi ten chinh project root).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$CandidatePath,
        [Parameter(Mandatory = $true)][string]$RootPath,
        [switch]$RejectRootItself
    )
    $candidate = ConvertTo-AiTeamCanonicalDirPath -Path $CandidatePath
    $root = ConvertTo-AiTeamCanonicalDirPath -Path $RootPath
    $isEqual = [string]::Equals($candidate, $root, [System.StringComparison]::OrdinalIgnoreCase)
    if ($isEqual) {
        if ($RejectRootItself) {
            return @{ Contained = $false; Reason = 'Candidate chinh la project root - khong duoc xoa/di chuyen/doi ten project root' }
        }
        return @{ Contained = $true; Reason = 'ok (candidate == root)' }
    }
    $prefixed = $candidate.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)
    if ($prefixed) { return @{ Contained = $true; Reason = 'ok' } }
    return @{ Contained = $false; Reason = "Candidate '$candidate' khong nam trong project root '$root'" }
}

function Test-AiTeamReparsePointChain {
    <#
    Muc 3.2/3.3 - kiem tra TUNG cap thu muc DA TON TAI tu RootPath xuong toi Path (hoac
    toi nearest existing component neu Path chua ton tai het) co phai
    symlink/junction/reparse point khong. Chi kiem tra cac component DA TON TAI THAT
    tren dia - component chua ton tai tu no khong the la reparse point.
    Tra ve @{ Clean = $true/$false; ReparseAt = <path bi phat hien, neu co> }
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RootPath,
        [Parameter(Mandatory = $true)][string]$Path
    )
    $root = ConvertTo-AiTeamCanonicalDirPath -Path $RootPath
    $target = [System.IO.Path]::GetFullPath($Path)

    # Danh sach component tu root xuong target (chi phan nam duoi root).
    if (-not $target.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
        return @{ Clean = $false; ReparseAt = $target; Reason = 'Path ngoai root, khong the kiem tra chain' }
    }
    $relative = $target.Substring($root.Length).Trim('\')
    $parts = @()
    if ($relative) { $parts = $relative -split '\\' }

    $current = $root
    # Kiem tra ban than root truoc (root phai la thu muc that, khong phai reparse point).
    try {
        $rootItem = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if ($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            return @{ Clean = $false; ReparseAt = $current; Reason = 'Project root tu no la reparse point' }
        }
    } catch {
        return @{ Clean = $false; ReparseAt = $current; Reason = 'Khong doc duoc project root de kiem tra reparse point' }
    }

    foreach ($part in $parts) {
        $current = Join-Path $current $part
        if (-not (Test-Path -LiteralPath $current)) {
            # Component chua ton tai - dung lai, phan con lai xu ly boi Resolve-AiTeamDestinationCandidate.
            break
        }
        try {
            $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        } catch {
            return @{ Clean = $false; ReparseAt = $current; Reason = 'Khong doc duoc component de kiem tra reparse point' }
        }
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            return @{ Clean = $false; ReparseAt = $current; Reason = "Phat hien symlink/junction/reparse point tai '$current'" }
        }
    }
    return @{ Clean = $true; ReparseAt = $null; Reason = 'ok' }
}

function Resolve-AiTeamDestinationCandidate {
    <#
    Muc 3.3 CHOT - xu ly destination CHUA ton tai. Tim nearest existing parent, kiem
    tra reparse point tren toan bo phan da ton tai (tai su dung
    Test-AiTeamReparsePointChain), validate leaf/new component (khong '..', khong ky
    tu cam, khong rong), ghep lai thanh candidate path day du.
    Tra ve @{ Ok = $true/$false; CandidatePath = <path>; Reason = <string> }
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RootPath,
        [Parameter(Mandatory = $true)][string]$FullPathNotYetExisting
    )
    $root = ConvertTo-AiTeamCanonicalDirPath -Path $RootPath
    $target = [System.IO.Path]::GetFullPath($FullPathNotYetExisting)

    if ($target.TrimEnd('\').Length -eq 0) {
        return @{ Ok = $false; CandidatePath = $null; Reason = 'Destination rong' }
    }

    # Validate tung component (ca phan da ton tai lan chua ton tai) khong chua ky tu cam.
    $invalidChars = [System.IO.Path]::GetInvalidFileNameChars()
    $relative = ''
    if ($target.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
        $relative = $target.Substring($root.Length).Trim('\')
    }
    if (-not $relative) {
        return @{ Ok = $false; CandidatePath = $null; Reason = 'Destination khong nam duoi project root' }
    }
    $parts = $relative -split '\\'
    foreach ($p in $parts) {
        if ($p -eq '..' -or $p -eq '.' -or [string]::IsNullOrWhiteSpace($p)) {
            return @{ Ok = $false; CandidatePath = $null; Reason = "Component path khong hop le: '$p'" }
        }
        foreach ($c in $invalidChars) {
            if ($p.IndexOf($c) -ge 0) {
                return @{ Ok = $false; CandidatePath = $null; Reason = "Component path chua ky tu cam: '$p'" }
            }
        }
    }

    # Tim nearest existing parent + kiem tra reparse chain tren phan da ton tai.
    $chainResult = Test-AiTeamReparsePointChain -RootPath $root -Path $target
    if (-not $chainResult.Clean) {
        return @{ Ok = $false; CandidatePath = $null; Reason = $chainResult.Reason }
    }

    # Ghep lai va containment-check toan bo chuoi ghep (goi tu noi goi ham nay).
    return @{ Ok = $true; CandidatePath = $target; Reason = 'ok' }
}

# ---------------------------------------------------------------------------
# Hardlink / NTFS ADS / final-path-from-handle (muc 3.4) - P/Invoke Win32.
# ---------------------------------------------------------------------------
$script:AiTeamNativeTypeLoaded = $false
function Initialize-AiTeamNativeFileInfoType {
    if ($script:AiTeamNativeTypeLoaded) { return }
    if (-not ('AiTeamFileHandleInfo' -as [type])) {
        Add-Type -Language CSharp -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class AiTeamFileHandleInfo {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateFile(
        string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition,
        uint dwFlagsAndAttributes, IntPtr hTemplateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetFileInformationByHandle(IntPtr hFile, out BY_HANDLE_FILE_INFORMATION lpFileInformation);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern uint GetFinalPathNameByHandle(IntPtr hFile, StringBuilder lpszFilePath, uint cchFilePath, uint dwFlags);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    [StructLayout(LayoutKind.Sequential)]
    private struct BY_HANDLE_FILE_INFORMATION {
        public uint FileAttributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME CreationTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastAccessTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWriteTime;
        public uint VolumeSerialNumber;
        public uint FileSizeHigh;
        public uint FileSizeLow;
        public uint NumberOfLinks;
        public uint FileIndexHigh;
        public uint FileIndexLow;
    }

    private const uint GENERIC_READ = 0x80000000;
    private const uint FILE_SHARE_READ = 0x1;
    private const uint FILE_SHARE_WRITE = 0x2;
    private const uint FILE_SHARE_DELETE = 0x4;
    private const uint OPEN_EXISTING = 3;
    private const uint FILE_FLAG_BACKUP_SEMANTICS = 0x02000000;

    public static string GetInfo(string path) {
        IntPtr handle = CreateFile(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
            IntPtr.Zero, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, IntPtr.Zero);
        if (handle == IntPtr.Zero || handle.ToInt64() == -1) {
            return "ERROR:CreateFile failed code=" + Marshal.GetLastWin32Error();
        }
        try {
            BY_HANDLE_FILE_INFORMATION info;
            if (!GetFileInformationByHandle(handle, out info)) {
                return "ERROR:GetFileInformationByHandle failed code=" + Marshal.GetLastWin32Error();
            }
            StringBuilder sb = new StringBuilder(4096);
            uint len = GetFinalPathNameByHandle(handle, sb, (uint)sb.Capacity, 0);
            string finalPath = len > 0 ? sb.ToString() : "";
            ulong fileId = ((ulong)info.FileIndexHigh << 32) | info.FileIndexLow;
            return "OK|" + info.NumberOfLinks + "|" + fileId + "|" + finalPath;
        } finally {
            CloseHandle(handle);
        }
    }
}
"@
    }
    $script:AiTeamNativeTypeLoaded = $true
}

function Get-AiTeamNativeFileHandleInfo {
    <# Tra ve @{ Ok; NumberOfLinks; FileId; FinalPath; Reason } bang GetFileInformationByHandle/GetFinalPathNameByHandle that qua P/Invoke. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    try {
        Initialize-AiTeamNativeFileInfoType
        $raw = [AiTeamFileHandleInfo]::GetInfo($Path)
        if ($raw -like 'ERROR:*') {
            return @{ Ok = $false; NumberOfLinks = 0; FileId = $null; FinalPath = $null; Reason = $raw.Substring(6) }
        }
        $fields = $raw -split '\|', 4
        return @{ Ok = $true; NumberOfLinks = [uint32]$fields[1]; FileId = $fields[2]; FinalPath = $fields[3]; Reason = 'ok' }
    } catch {
        return @{ Ok = $false; NumberOfLinks = 0; FileId = $null; FinalPath = $null; Reason = "P/Invoke that bai: $($_.Exception.Message)" }
    }
}

function Test-AiTeamHardlinkOrAds {
    <#
    Muc 3.4 - deny mutation khi nNumberOfLinks > 1 (khong co gang xac dinh lien ket kia
    o trong hay ngoai root - deny vo dieu kien). Reject NTFS Alternate Data Stream
    (ca cu phap 'file.txt:stream' trong ten path lan enumerate stream that qua
    Get-Item -Stream). Chi ap dung cho file DA TON TAI (target cua delete/move/
    overwrite/Write-vao-file-co-san) - file/component chua ton tai khong co gi de
    kiem tra.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    # Bo qua tien to o dia ('C:\') truoc khi kiem tra dau ':' con lai - ADS luon co dang
    # '<path-that>:<stream-name>', vi du 'file.txt:evil' hoac 'C:\a\file.txt:evil'.
    $withoutDrive = $Path
    if ($withoutDrive -match '^[A-Za-z]:\\') { $withoutDrive = $withoutDrive.Substring(3) }
    if ($withoutDrive.IndexOf(':') -ge 0) {
        return @{ Violation = $true; Reason = "Path chua cu phap Alternate Data Stream: '$Path'" }
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return @{ Violation = $false; Reason = 'khong phai file (thu muc hoac chua ton tai) - bo qua kiem tra hardlink/ADS' }
    }

    try {
        $streams = @(Get-Item -LiteralPath $Path -Stream * -ErrorAction Stop | Where-Object { $_.Stream -ne ':$DATA' })
        if ($streams.Count -gt 0) {
            return @{ Violation = $true; Reason = "Phat hien Alternate Data Stream tren file: $($streams[0].Stream)" }
        }
    } catch {
        # Get-Item -Stream khong ho tro tren volume/filesystem nay (vd khong phai NTFS) - bo qua, khong fail-closed vi day
        # la kha nang mo rong cua PowerShell/filesystem, khong phai loi bao mat.
    }

    $handleInfo = Get-AiTeamNativeFileHandleInfo -Path $Path
    if (-not $handleInfo.Ok) {
        return @{ Violation = $true; Reason = "Khong xac dinh duoc hardlink count (fail-closed): $($handleInfo.Reason)" }
    }
    if ($handleInfo.NumberOfLinks -gt 1) {
        return @{ Violation = $true; Reason = "File co $($handleInfo.NumberOfLinks) hardlink - deny vo dieu kien (muc 3.4)" }
    }
    return @{ Violation = $false; Reason = 'ok'; FinalPath = $handleInfo.FinalPath }
}

function Test-AiTeamProtectedPath {
    <#
    Muc 4 - protected path check. Ap dung cho ca source lan destination cua moi action.
    QuarantineDir: chi caller noi bo (delete_path ghi quarantine / restore_path doc
    quarantine) duoc phep set -AllowQuarantineInternal de bo qua check nay cho chinh
    quarantine dir; moi caller khac (Write/Edit, copy/move/rename thuong) LUON bi deny
    neu candidate nam trong quarantine.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$CandidatePath,
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [switch]$AllowQuarantineInternal
    )
    $candidate = [System.IO.Path]::GetFullPath($CandidatePath)
    $root = ConvertTo-AiTeamCanonicalDirPath -Path $ProjectRoot
    $quarantineDir = Join-Path $root '.ai-team\quarantine'

    if (-not $AllowQuarantineInternal) {
        $qCheck = Test-AiTeamPathContainment -CandidatePath $candidate -RootPath $quarantineDir
        if ($qCheck.Contained) {
            return @{ Protected = $true; Reason = '.ai-team/quarantine/** chi duoc thao tac qua delete_path/restore_path noi bo' }
        }
    }

    $fixedProtected = @(
        (Join-Path $root '.claude\settings.json'),
        (Join-Path $root '.claude\settings.local.json'),
        (Join-Path $root '.mcp.json'),
        (Join-Path $root '.ai-team\graphify-state.json'),
        (Join-Path $root '.graphifyignore')
    )
    foreach ($p in $fixedProtected) {
        if ([string]::Equals($p, $candidate, [System.StringComparison]::OrdinalIgnoreCase)) {
            return @{ Protected = $true; Reason = "Protected control-plane file: $p" }
        }
    }

    $protectedDirs = @(
        (Join-Path $root '.claude\hooks'), (Join-Path $root '.git'),
        (Join-Path $root 'graphify-out'), (Join-Path $root '.ai-team\runtime')
    )
    foreach ($d in $protectedDirs) {
        $c = Test-AiTeamPathContainment -CandidatePath $candidate -RootPath $d
        if ($c.Contained) { return @{ Protected = $true; Reason = "Protected directory: $d" } }
        if ([string]::Equals((ConvertTo-AiTeamCanonicalDirPath -Path $candidate), (ConvertTo-AiTeamCanonicalDirPath -Path $d), [System.StringComparison]::OrdinalIgnoreCase)) {
            return @{ Protected = $true; Reason = "Protected directory itself: $d" }
        }
    }

    $leaf = Split-Path -Leaf $candidate
    if ($leaf -imatch $script:AiTeamSecretPathPatterns -or $candidate -imatch $script:AiTeamSecretPathPatterns) {
        return @{ Protected = $true; Reason = "Khop pattern secret/credential (dong bo pre-tool-use-guard.ps1): '$leaf'" }
    }

    return @{ Protected = $false; Reason = 'ok' }
}

function Get-AiTeamFullPathValidation {
    <#
    Ham dieu phoi chinh (muc 3 tron ven) - dung chung boi control-plane-guard.ps1
    (native Write/Edit) va project-file-guard.ps1 (6 structured action).

    Tham so:
      -RawPath          duong dan tho tu request/tool_input (co the absolute hoac relative).
      -ProjectDir        cwd cua hook (payload.cwd) - dung de doc settings.json.
      -HookScriptDir     $PSScriptRoot cua SCRIPT GOI (cho self-consistency check).
      -MustExist         $true neu target BAT BUOC da ton tai (delete/move-source/rename-source/
                          restore-overwrite-target); $false neu duoc phep chua ton tai
                          (create/copy-dest/move-dest/Write file moi).
      -RejectRootItself  $true cho delete/move/rename (khong duoc target chinh la project root).
      -CheckHardlinkAds  $true khi target la file DA TON TAI sap bi mutate that (xoa/ghi de).
      -AllowQuarantineInternal  chi true khi goi tu delete_path (ghi quarantine)/restore_path (doc quarantine).

    Tra ve @{ Allowed; Reason; CanonicalPath; ProjectRoot }
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RawPath,
        [Parameter(Mandatory = $true)][string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookScriptDir,
        [bool]$MustExist = $false,
        [switch]$RejectRootItself,
        [switch]$CheckHardlinkAds,
        [switch]$AllowQuarantineInternal
    )
    if ([string]::IsNullOrWhiteSpace($RawPath)) {
        return @{ Allowed = $false; Reason = 'Path rong - fail-closed'; CanonicalPath = $null; ProjectRoot = $null }
    }

    $consistency = Test-AiTeamProjectRootConsistency -HookScriptDir $HookScriptDir -ProjectDir $ProjectDir
    if (-not $consistency.Ok) {
        return @{ Allowed = $false; Reason = $consistency.Reason; CanonicalPath = $null; ProjectRoot = $null }
    }
    $root = $consistency.RegisteredRoot

    # Muc 3.1 - absolute hoac relative deu duoc ho tro.
    $isAbsolute = [System.IO.Path]::IsPathRooted($RawPath)
    try {
        if ($isAbsolute) {
            $fullPath = [System.IO.Path]::GetFullPath($RawPath)
        } else {
            if ($RawPath -match '\.\.') {
                return @{ Allowed = $false; Reason = "Relative path chua '..': '$RawPath'"; CanonicalPath = $null; ProjectRoot = $root }
            }
            $fullPath = [System.IO.Path]::GetFullPath((Join-Path $root $RawPath))
        }
    } catch {
        return @{ Allowed = $false; Reason = "Khong resolve duoc path (fail-closed): $($_.Exception.Message)"; CanonicalPath = $null; ProjectRoot = $root }
    }

    # Muc 3.2 - containment boundary chinh xac.
    $containment = Test-AiTeamPathContainment -CandidatePath $fullPath -RootPath $root -RejectRootItself:$RejectRootItself
    if (-not $containment.Contained) {
        return @{ Allowed = $false; Reason = $containment.Reason; CanonicalPath = $null; ProjectRoot = $root }
    }

    $exists = Test-Path -LiteralPath $fullPath
    if ($MustExist -and -not $exists) {
        return @{ Allowed = $false; Reason = "Target bat buoc phai ton tai nhung khong tim thay: '$fullPath'"; CanonicalPath = $null; ProjectRoot = $root }
    }

    if ($exists) {
        # Muc 3.2 - kiem tra reparse point tren toan bo chain (bao gom chinh no).
        $chain = Test-AiTeamReparsePointChain -RootPath $root -Path $fullPath
        if (-not $chain.Clean) {
            return @{ Allowed = $false; Reason = $chain.Reason; CanonicalPath = $null; ProjectRoot = $root }
        }
    } else {
        # Muc 3.3 - destination chua ton tai.
        $destResult = Resolve-AiTeamDestinationCandidate -RootPath $root -FullPathNotYetExisting $fullPath
        if (-not $destResult.Ok) {
            return @{ Allowed = $false; Reason = $destResult.Reason; CanonicalPath = $null; ProjectRoot = $root }
        }
    }

    # Muc 4 - protected path (source va destination deu phai qua buoc nay o cap goi).
    $protectedCheck = Test-AiTeamProtectedPath -CandidatePath $fullPath -ProjectRoot $root -AllowQuarantineInternal:$AllowQuarantineInternal
    if ($protectedCheck.Protected) {
        return @{ Allowed = $false; Reason = $protectedCheck.Reason; CanonicalPath = $null; ProjectRoot = $root }
    }

    # Muc 3.4 - hardlink/ADS, chi khi target da ton tai VA la file sap bi mutate that.
    if ($CheckHardlinkAds -and $exists -and (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        $hardlinkCheck = Test-AiTeamHardlinkOrAds -Path $fullPath
        if ($hardlinkCheck.Violation) {
            return @{ Allowed = $false; Reason = $hardlinkCheck.Reason; CanonicalPath = $null; ProjectRoot = $root }
        }
        # Muc 3.4 - kiem tra lai containment tren final path THAT lay tu handle (khong
        # chi dua vao chuoi path da canonicalize truoc do) - phong path bi thay doi y
        # nghia giua luc validate chuoi va luc mo handle that.
        if ($hardlinkCheck.FinalPath) {
            $finalPathNormalized = $hardlinkCheck.FinalPath
            if ($finalPathNormalized.StartsWith('\\?\')) { $finalPathNormalized = $finalPathNormalized.Substring(4) }
            $finalContainment = Test-AiTeamPathContainment -CandidatePath $finalPathNormalized -RootPath $root -RejectRootItself:$RejectRootItself
            if (-not $finalContainment.Contained) {
                return @{ Allowed = $false; Reason = "Final path tu handle khong nam trong root (fail-closed): $finalPathNormalized"; CanonicalPath = $null; ProjectRoot = $root }
            }
        }
    }

    return @{ Allowed = $true; Reason = 'ok'; CanonicalPath = $fullPath; ProjectRoot = $root }
}

function Get-AiTeamTreeManifestHash {
    <# Muc 5.4 snapshot schema - SHA-256 xac dinh-duoc cua toan bo cay thu muc (deterministic). #>
    param([Parameter(Mandatory = $true)][string]$DirectoryPath)
    $root = ConvertTo-AiTeamCanonicalDirPath -Path $DirectoryPath
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Force)
    # Sap xep theo relative path bang Ordinal comparer tuong minh - KHONG dung Sort-Object
    # mac dinh (culture-aware, ket qua co the khac nhau giua cac may/locale, khong phu
    # hop cho quyet dinh bao mat/hash xac dinh-duoc).
    $byRel = @{}
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\').Replace('\', '/')
        $byRel[$rel] = $f
    }
    $relArray = [string[]]@($byRel.Keys)
    [Array]::Sort($relArray, [System.StringComparer]::Ordinal)

    $sb = New-Object System.Text.StringBuilder
    foreach ($rel in $relArray) {
        $f = $byRel[$rel]
        $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        [void]$sb.AppendFormat("{0}|{1}|{2}`n", $rel, $hash, $f.Length)
    }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($sb.ToString())
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-AiTeamFileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

# ---------------------------------------------------------------------------
# Graphify Checkpoint Auto-Refresh (delta v1.2.1) - dirty tracking + runtime graph
# freshness, dung chung boi graphify-dirty-tracker.ps1 (PreToolUse), project-file-
# guard.ps1 (structured action), task-completed-quality-guard.ps1 (checkpoint trigger)
# va graphify-refresh.ps1 (executor). Tat ca deu fail-safe: loi o day KHONG BAO GIO duoc
# lam chan/hong mot tool call hay TaskCompleted hop le - day la lop tien ich, khong phai
# security boundary (khac han cac ham containment/protected-path o tren).
# ---------------------------------------------------------------------------

$script:AiTeamGraphifyDirtyExcludeDirs = @(
    # '.ai-team', '.mcp.json', '.claude' loai tru vi day la control-plane/bookkeeping cua
    # framework (state, log, MCP config, agents/hooks/skills/settings) - KHONG phai source
    # code cua project. Loi da xac nhan thuc nghiem: neu khong loai tru, moi lan refresh tu
    # ghi .ai-team/graphify-state.json + .ai-team/reports/graphify-refresh.log se lam
    # graph.json bi coi la "stale gia" vinh vien (mtime cua chinh file bookkeeping do luon
    # moi hon graph.json vua ghi xong); tuong tu, Write/Edit vao task-checkpoints.md/
    # decision-log.md se bi danh dau GRAPH_DIRTY sai du khong lien quan cau truc code.
    'graphify-out', '.git', '.dart_tool', 'build', 'node_modules', 'vendor', 'dist',
    'cache', 'tmp', 'temp', '.ai-team', '.ai-team-backup', '.mcp.json', '.claude'
)
$script:AiTeamGraphifyDirtySkipExtensions = @(
    '.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico', '.bmp', '.svg',
    '.mp4', '.mp3', '.wav', '.mov', '.avi', '.ttf', '.otf', '.woff', '.woff2',
    '.zip', '.7z', '.rar', '.exe', '.dll', '.so', '.dylib', '.pdb', '.pdf'
)

function Test-AiTeamGraphifyPathIsDirty {
    <#
    Muc III chi thi delta v1.2.1 - tra ve $true neu RelativePath duoc coi la "anh huong
    cau truc" va nen danh dau GRAPH_DIRTY. Tra ve $false cho graphify-out/**, .git/**,
    cac thu muc build/cache/generated pho bien, va binary/image asset - QUAN TRONG: day
    la co che duy nhat ngan thay doi BEN TRONG graphify-out (do chinh Graphify ghi lai
    graph.json/graph.html/... trong luc refresh) tu kich hoat mot vong refresh moi (muc
    III yeu cau tuong minh).
    #>
    param([Parameter(Mandatory = $true)][string]$RelativePath)
    $rel = $RelativePath.TrimStart('\', '/')
    foreach ($ex in $script:AiTeamGraphifyDirtyExcludeDirs) {
        if ($rel -like "$ex\*" -or $rel -like "$ex/*" -or $rel -eq $ex) { return $false }
    }
    $ext = [System.IO.Path]::GetExtension($rel).ToLowerInvariant()
    if ($script:AiTeamGraphifyDirtySkipExtensions -contains $ext) { return $false }
    return $true
}

function Get-AiTeamGraphifyStatePath {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)
    return (Join-Path $ProjectRoot '.ai-team\graphify-state.json')
}

function Test-AiTeamGraphifyConfigured {
    <# $true neu project nay da duoc cai voi -EnableGraphify (co .ai-team/graphify-state.json). #>
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)
    return (Test-Path -LiteralPath (Get-AiTeamGraphifyStatePath -ProjectRoot $ProjectRoot))
}

function Add-AiTeamGraphifyDirtyFile {
    <#
    Muc III - danh dau GRAPH_DIRTY + ghi nhan RelativePath vao 'dirty_files' khi Graphify
    duoc cau hinh cho project (state file ton tai) VA refresh_mode != 'disabled' VA path
    duoc coi la anh huong cau truc (Test-AiTeamGraphifyPathIsDirty). No-op im lang neu
    Graphify chua duoc cau hinh - dam bao KHONG anh huong project khong bat -EnableGraphify.
    Fail-safe tuyet doi (moi loi bi nuot). Retry ngan (toi da 5 lan) khi ghi dung do -
    day la trang thai tien ich best-effort, khong phai co che an toan/bao mat nen khong
    can atomic-rename state-machine nhu pending-operation cua delete/move/rename.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )
    try {
        $statePath = Get-AiTeamGraphifyStatePath -ProjectRoot $ProjectRoot
        if (-not (Test-Path -LiteralPath $statePath)) { return }
        if (-not (Test-AiTeamGraphifyPathIsDirty -RelativePath $RelativePath)) { return }

        for ($attempt = 0; $attempt -lt 5; $attempt++) {
            try {
                $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$state.refresh_mode -eq 'disabled') { return }
                $dirtyFiles = @($state.dirty_files)
                $normalizedRel = $RelativePath.Replace('/', '\')
                if ($dirtyFiles -notcontains $normalizedRel) {
                    $dirtyFiles += $normalizedRel
                    if ($dirtyFiles.Count -gt 500) { $dirtyFiles = $dirtyFiles[($dirtyFiles.Count - 500)..($dirtyFiles.Count - 1)] }
                }
                $state.graph_dirty = $true
                $state.dirty_files = $dirtyFiles
                ($state | ConvertTo-Json -Depth 10) | Set-Content -Path $statePath -Encoding UTF8
                return
            } catch {
                Start-Sleep -Milliseconds (Get-Random -Minimum 20 -Maximum 80)
            }
        }
    } catch { }
}

function Get-AiTeamGraphifyGraphStatus {
    <#
    Ban RUNTIME (dung boi graphify-refresh.ps1, chay ben trong project da cai) cua kiem
    tra freshness graph.json - xem ham song song 'Get-GraphifyGraphStatus' trong
    installer/lib/common.ps1 (ban CAI DAT-THOI, dung de bao cao trong installer). Ca hai
    cai dat DOC LAP nhau du cung 1 thuat toan don gian (so sanh mtime, best-effort) - day
    la 2 boi canh thuc thi khac nhau (script installer chay tren may Product Owner vs
    hook/executor chay ben trong repo da cai), khong chia se qua dot-source vi
    installer/lib/common.ps1 khong duoc copy vao project dich.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)
    $graphPath = Join-Path $ProjectRoot 'graphify-out\graph.json'
    if (-not (Test-Path -LiteralPath $graphPath)) {
        return @{ Status = 'GRAPH_MISSING'; Reason = "Khong tim thay $graphPath" }
    }
    try {
        $null = Get-Content -LiteralPath $graphPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return @{ Status = 'GRAPH_INVALID'; Reason = "graph.json khong parse duoc: $($_.Exception.Message)" }
    }
    $graphTime = (Get-Item -LiteralPath $graphPath).LastWriteTimeUtc
    $newestSourceTime = $null
    try {
        $rootFull = (Get-Item -LiteralPath $ProjectRoot).FullName
        $files = Get-ChildItem -LiteralPath $ProjectRoot -Recurse -File -Force -ErrorAction Stop
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($rootFull.Length).TrimStart('\', '/')
            $skip = $false
            foreach ($ex in $script:AiTeamGraphifyDirtyExcludeDirs) {
                if ($rel -like "$ex\*" -or $rel -eq $ex) { $skip = $true; break }
            }
            if ($skip) { continue }
            if (-not $newestSourceTime -or $f.LastWriteTimeUtc -gt $newestSourceTime) { $newestSourceTime = $f.LastWriteTimeUtc }
        }
    } catch {
        return @{ Status = 'GRAPH_INVALID'; Reason = "Khong quet duoc source de so sanh freshness: $($_.Exception.Message)" }
    }
    if ($newestSourceTime -and $newestSourceTime -gt $graphTime) {
        return @{ Status = 'GRAPH_STALE'; Reason = 'graph.json cu hon file nguon moi nhat.' }
    }
    return @{ Status = 'GRAPH_OK'; Reason = 'ok' }
}

function Invoke-AiTeamGraphifyCheckpointTrigger {
    <#
    Muc IV/V chi thi delta v1.2.1 - goi tu task-completed-quality-guard.ps1 CHI SAU KHI
    checkpoint da duoc xac nhan hop le (task thuc su hoan thanh, khong phai truoc do).
    Chi kich hoat MOT tien trinh refresh NEN (background, Start-Process khong -Wait,
    khong bao gio lam TaskCompleted cho doi) khi TOAN BO dieu kien sau dung:
      1) refresh_mode == 'checkpoint'.
      2) graph_dirty == $true, HOAC graph.json chua ton tai (lan dau), HOAC
         Get-AiTeamGraphifyGraphStatus tra ve GRAPH_STALE - muc V chi thi verification-gate:
         "GRAPH_STALE hoac GRAPH_MISSING trong checkpoint mode ... refresh mot lan truoc
         phan tich kien truc". Truoc ban sua nay, trigger CHI kiem tra graph_dirty/missing,
         BO SOT truong hop graph bi stale qua mtime nhung dirty-tracking khong ghi nhan
         duoc (vd source bi sua boi cong cu ngoai Claude Code) - da xac nhan la khoang
         trong thuc su, sua o day.
      3) Khong con structured operation dang pending/processing
         (.ai-team/quarantine/*/pending.json|processing.json) - muc IV.1.
      4) Khong co refresh khac dang chay (lock file chua ton tai) - muc IV.5. Day chi la
         kiem tra SO BO (advisory) de tranh spawn thua - tinh loai tru THAT SU do chinh
         graphify-refresh.ps1 dam bao qua tao file lock nguyen tu (atomic CreateNew).
      5) "Khong co native mutation batch dang thuc hien" (muc IV.2) duoc dam bao BOI CHINH
         thoi diem goi ham nay: TaskCompleted chi phat sinh giua 2 lan goi tool cua agent
         (khong co tool call nao dang chay dong thoi trong cung 1 phien) - khong can kiem
         tra bo sung.
    Fail-safe tuyet doi: MOI loi o day bi nuot (catch rong ben trong) - khong bao gio anh
    huong ket qua TaskCompleted.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectDir,
        [Parameter(Mandatory = $true)][string]$HookScriptDir
    )
    try {
        $statePath = Join-Path $ProjectDir '.ai-team\graphify-state.json'
        if (-not (Test-Path -LiteralPath $statePath)) { return }
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$state.refresh_mode -ne 'checkpoint') { return }

        $graphPath = Join-Path $ProjectDir 'graphify-out\graph.json'
        $graphMissing = -not (Test-Path -LiteralPath $graphPath)
        $isDirty = [bool]$state.graph_dirty
        $isStale = $false
        if (-not $graphMissing -and -not $isDirty) {
            $graphStatus = Get-AiTeamGraphifyGraphStatus -ProjectRoot $ProjectDir
            $isStale = ($graphStatus.Status -eq 'GRAPH_STALE')
        }
        if (-not $graphMissing -and -not $isDirty -and -not $isStale) { return }

        $quarantineRoot = Join-Path $ProjectDir '.ai-team\quarantine'
        if (Test-Path -LiteralPath $quarantineRoot) {
            $pendingOrProcessing = @(Get-ChildItem -LiteralPath $quarantineRoot -Recurse -File -Include 'pending.json', 'processing.json' -ErrorAction SilentlyContinue)
            if ($pendingOrProcessing.Count -gt 0) { return }
        }

        $lockPath = Join-Path $ProjectDir '.ai-team\runtime\graphify-refresh.lock'
        if (Test-Path -LiteralPath $lockPath) { return }

        $refreshScript = Join-Path $HookScriptDir 'graphify-refresh.ps1'
        if (-not (Test-Path -LiteralPath $refreshScript)) { return }

        Start-Process -FilePath 'powershell.exe' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $refreshScript, '-Action', 'refresh') `
            -WindowStyle Hidden -WorkingDirectory $ProjectDir | Out-Null
    } catch { }
}
