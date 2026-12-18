<#
.SYNOPSIS
  Free "post straight to the Speedio" setup for Fusion 360 (Brother CNC-C00).

.DESCRIPTION
  Gives you two drive letters:

    S:  POSTING drive. Point Fusion's output folder here. Every O####.NC that
        lands on S: is sent to the machine over FTP within a few seconds,
        overwriting the program of the same number. Fusion's habit of renaming
        the old file to .bak happens on the PC only, so the control never sees it.

    M:  BROWSE drive (read-only). Shows what is in the machine's memory right
        now, using rclone + WinFsp. Read-only on purpose: the C00's FTP server
        refuses renames and temp file names, which a read/write mount needs.

  Why: in testing, the C00 answered 550 to rclone's "*.partial" temp uploads and
  to Fusion's rename of O####.NC -> O####.bak. The posting drive avoids both by
  sending each finished file with a single FTP STOR to its final name.
  Each upload is sent with Windows' own FTP client. The machine's copy is
  deleted first, because the C00 reports success on an upload over an
  existing program but keeps the old one.

  Uses only free software: rclone (MIT), WinFsp (GPLv3 + FLOSS exception, free
  to use), and Windows' built-in "subst". No admin rights needed except the
  one-time WinFsp install.

  Several machines: run it once per machine with its own -Name and letters,
  e.g. -Name Speedio2 -DriveLetter T -BrowseLetter N. Each machine gets its
  own posting folder, log and login, and they never interfere.

  Run from a NORMAL (not "Run as administrator") PowerShell window.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Install-SpeedioDrive.ps1 -MachineIP 192.168.1.50 -User myftpuser
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)] [string] $MachineIP,
  [int]    $Port         = 21,
  [string] $User         = "",               # blank = anonymous
  [string] $DriveLetter  = "S",              # posting drive (Fusion output)
  [string] $BrowseLetter = "M",              # read-only view of the machine; "" to skip
  [string] $PostFolder   = "",               # real folder behind the posting drive (default C:\SpeedioPost, or C:\SpeedioPost-<Name>)
  [string] $Name         = "Speedio",        # letters/digits only; use Speedio2 etc. for more machines
  [switch] $Reconfigure                      # re-enter host/user/password even if already saved
)

$ErrorActionPreference = "Stop"
$DriveLetter  = $DriveLetter.Trim().TrimEnd(':').ToUpper()
$BrowseLetter = $BrowseLetter.Trim().TrimEnd(':').ToUpper()
if ($BrowseLetter -eq "NONE") { $BrowseLetter = "" }
if (-not $PostFolder) { $PostFolder = if ($Name -eq "Speedio") { "C:\SpeedioPost" } else { "C:\SpeedioPost-$Name" } }
function Fail($m) { Write-Host ""; Write-Warning $m; exit 1 }
if ($Name -notmatch '^[A-Za-z0-9]{1,20}$') { Fail "Machine name '$Name' must be 1-20 letters or digits, no spaces." }
if ($DriveLetter -notmatch '^[D-Z]$') { Fail "Posting drive letter must be one letter from D to Z." }
if ($BrowseLetter -and $BrowseLetter -notmatch '^[D-Z]$') { Fail "Browse drive letter must be one letter from D to Z, or blank for none." }
if ($BrowseLetter -eq $DriveLetter) { Fail "The posting and browse drives need different letters." }
$Home_    = Join-Path $env:LOCALAPPDATA "SpeedioDrive"
$Rclone   = Join-Path $Home_ "rclone.exe"
$Conf     = Join-Path $Home_ "rclone.conf"
$Uploader = Join-Path $Home_ "SpeedioUploader.ps1"
$PS       = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$Shortcut = Join-Path ([Environment]::GetFolderPath("Startup")) "SpeedioDrive-$Name.lnk"

function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }

# Other machines already set up on this PC (one Startup shortcut each)
$StartupDir = [Environment]::GetFolderPath("Startup")
$Others = @(Get-ChildItem $StartupDir -Filter "SpeedioDrive-*.lnk" -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -ne "SpeedioDrive-$Name.lnk" } | ForEach-Object {
    $a = (New-Object -ComObject WScript.Shell).CreateShortcut($_.FullName).Arguments
    [pscustomobject]@{
      Name   = $_.BaseName.Substring(13); Args = $a
      Drive  = [regex]::Match($a, '-DriveLetter (\w)').Groups[1].Value.ToUpper()
      Browse = [regex]::Match($a, '-BrowseLetter "(\w?)"').Groups[1].Value.ToUpper()
      Folder = [regex]::Match($a, '-PostFolder "([^"]+)"').Groups[1].Value }
  })
foreach ($o in $Others) {
  foreach ($l in @($DriveLetter, $BrowseLetter) | Where-Object { $_ }) {
    if ($l -eq $o.Drive -or $l -eq $o.Browse) { Fail "Drive $l`: is already used by machine '$($o.Name)'. Pick another letter." }
  }
  if ($o.Folder -and $o.Folder.TrimEnd('\') -eq $PostFolder.TrimEnd('\')) { Fail "Folder $PostFolder is already used by machine '$($o.Name)'. Use a different -PostFolder." }
}
# Starting over stops every Speedio process on this PC, so the other machines are restarted afterwards
function Restart-Others {
  foreach ($o in $Others) { Start-Process -WindowStyle Hidden -FilePath $PS -ArgumentList $o.Args }
}
New-Item -ItemType Directory -Force -Path $Home_, $PostFolder | Out-Null

# ------------------------------------------------- 0. stop anything already running
Step "Stopping any running Speedio drive for $Name"
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
  Where-Object { $_.CommandLine -like "*SpeedioUploader.ps1*-Name $Name *" } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='rclone.exe'" |
  Where-Object { $_.CommandLine -like "*`"$Name`:*" -or $_.CommandLine -like "* $Name`:*" } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
# Uploaders record their PID, and every rclone this kit starts lives in $Home_
Get-ChildItem $Home_ -Filter "uploader-*.pid" -ErrorAction SilentlyContinue | ForEach-Object {
  $id = [int](Get-Content $_.FullName -ErrorAction SilentlyContinue | Select-Object -First 1)
  if ($id -and $id -ne $PID) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
  Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
}
Get-Process rclone -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Home_*" } |
  Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Remove-Item (Join-Path $Home_ "cache") -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $Home_ "mount-$Name.cmd"), (Join-Path $Home_ "mount-debug.cmd") -Force -ErrorAction SilentlyContinue
try { Unregister-ScheduledTask -TaskName "SpeedioDrive-$Name" -Confirm:$false -ErrorAction Stop } catch { }
# Release the posting letter if a subst already holds it
if (((cmd /c subst) -join "`n") -match "(?m)^$DriveLetter`:\\") { cmd /c "subst $DriveLetter`: /D" | Out-Null }
for ($k = 0; $k -lt 5 -and (($BrowseLetter -and (Test-Path "$BrowseLetter`:\")) -or (Test-Path "$DriveLetter`:\")); $k++) { Start-Sleep 1 }
foreach ($l in @($DriveLetter, $BrowseLetter) | Where-Object { $_ }) {
  if (Test-Path "$l`:\") { Restart-Others; Fail "Drive $l`: is already in use on this PC (another program or a mapped drive). Free it, or pick another letter." }
}

# ---------------------------------------------------------------- 1. WinFsp
if ($BrowseLetter) {
  Step "Checking WinFsp (needed for the browse drive)"
  $winfsp = Get-ItemProperty "HKLM:\SOFTWARE\WOW6432Node\WinFsp" -ErrorAction SilentlyContinue
  if (-not $winfsp -and (Get-Command winget -ErrorAction SilentlyContinue)) {
    winget install --id WinFsp.WinFsp -e --accept-package-agreements --accept-source-agreements
    $winfsp = Get-ItemProperty "HKLM:\SOFTWARE\WOW6432Node\WinFsp" -ErrorAction SilentlyContinue
  }
  if (-not $winfsp) {
    Write-Warning "WinFsp not installed; skipping the browse drive. Get it from https://winfsp.dev/rel/ and re-run to add it."
    $BrowseLetter = ""
  } else { Write-Host "WinFsp OK" }
}

# ---------------------------------------------------------------- 2. rclone
Step "Checking rclone"
if (-not (Test-Path $Rclone)) {
  $arch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
  $zip  = Join-Path $env:TEMP "rclone-$arch.zip"
  $tmp  = Join-Path $env:TEMP "rclone-unzip"
  Invoke-WebRequest "https://downloads.rclone.org/rclone-current-windows-$arch.zip" -OutFile $zip -UseBasicParsing
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Expand-Archive $zip -DestinationPath $tmp
  Copy-Item (Get-ChildItem $tmp -Recurse -Filter rclone.exe | Select-Object -First 1).FullName $Rclone
  Remove-Item $zip, $tmp -Recurse -Force
}
& $Rclone version | Select-Object -First 1

# ---------------------------------------------------------------- 3. config
$haveRemote = (Test-Path $Conf) -and ((& $Rclone --config $Conf listremotes) -contains "$Name`:")
if ($haveRemote -and -not $Reconfigure) {
  Step "Using saved connection settings for $Name (add -Reconfigure to change them)"
} else {
  Step "Writing connection settings for $Name ($MachineIP`:$Port)"
  $plain = ""
  if ($User) {
    $sec   = Read-Host "FTP password for '$User' (leave blank if none)" -AsSecureString
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
  } else { $User = "anonymous" }
  & $Rclone --config $Conf config create $Name ftp `
      host=$MachineIP port=$Port user=$User pass=$plain `
      concurrency=2 disable_mlsd=true disable_epsv=true idle_timeout=30s `
      --obscure --non-interactive | Out-Null
  $plain = $null
}

# ---------------------------------------------------------------- 4. test
Step "Testing connection"
if (-not (Test-NetConnection $MachineIP -Port $Port -InformationLevel Quiet -WarningAction SilentlyContinue)) {
  Write-Warning "Can't reach $MachineIP port $Port right now (machine off or not on the network?)."
  Write-Host "Finishing setup anyway. Posting starts working once the machine is reachable." -ForegroundColor Yellow
  Write-Host "If the IP, user or password were typed wrong, run this again with -Reconfigure." -ForegroundColor Yellow
} else {
  $files = & $Rclone --config $Conf lsf "$Name`:" --max-depth 1
  if ($LASTEXITCODE -ne 0) { Restart-Others; Fail "The machine answered but the FTP login or listing failed. Run this again with -Reconfigure." }
  Write-Host "Connection OK ($(@($files).Count) files on the machine)"
}

# ---------------------------------------------------------------- 5. uploader
Step "Installing the uploader"
@'
# SpeedioUploader.ps1 - written by Install-SpeedioDrive.ps1. Runs hidden at sign-in.
# Maps the posting drive (subst), mounts the read-only browse drive, then sends
# every new or changed program in the posting folder to the machine.
param([string] $Name, [string] $PostFolder, [string] $DriveLetter, [string] $BrowseLetter)

$ErrorActionPreference = "Continue"
$Home_  = Join-Path $env:LOCALAPPDATA "SpeedioDrive"
$Rclone = Join-Path $Home_ "rclone.exe"
$Conf   = Join-Path $Home_ "rclone.conf"
$Log    = Join-Path $Home_ "uploader-$Name.log"
$State  = Join-Path $Home_ "sent-$Name.txt"
# File names the C00 keeps in its root folder (programs O####.NC, data files, etc.)
$Allowed = '^[A-Z0-9]{1,8}\.(NC|TC|CMT|LDR)$'

# Only one uploader per machine
$mutex = New-Object Threading.Mutex($false, "Local\SpeedioUploader-$Name")
if (-not $mutex.WaitOne(0)) { exit }

function Log($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m" | Add-Content $Log }
$PID | Set-Content (Join-Path $Home_ "uploader-$Name.pid")
if ((Test-Path $Log) -and (Get-Item $Log).Length -gt 1MB) { Move-Item $Log "$Log.old" -Force }

# Posting drive
New-Item -ItemType Directory -Force -Path $PostFolder | Out-Null
if (-not (Test-Path "$DriveLetter`:\")) { cmd /c "subst $DriveLetter`: `"$PostFolder`"" | Out-Null }
Log "Started (PID $PID, PC $env:COMPUTERNAME). Posting drive $DriveLetter`: = $PostFolder"

# Browse drive (read-only, so nothing ever tries a rename or temp upload the control refuses)
# If the machine is off, rclone can't mount yet, so this is retried every 30 s from the main loop.
$mount = $null; $nextMount = Get-Date
function Ensure-Browse {
  if (-not $BrowseLetter -or (Get-Date) -lt $script:nextMount) { return }
  $script:nextMount = (Get-Date).AddSeconds(30)
  if (Test-Path "$BrowseLetter`:\") { return }
  if ($script:mount -and -not $script:mount.HasExited) { return }
  $a = "mount `"$Name`:`" $BrowseLetter`: --config `"$Conf`" --read-only --network-mode " +
       "--volname `"\\$Name\Machine`" --dir-cache-time 5s --poll-interval 0 " +
       "--log-file `"$Home_\browse-$Name.log`" --log-level NOTICE --no-console"
  $script:mount = Start-Process -WindowStyle Hidden -FilePath $Rclone -ArgumentList $a -PassThru
  if (-not $script:mountLogged) { Log "Browse drive $BrowseLetter`: (read-only) mounting; retried every 30 s while the machine is unreachable"; $script:mountLogged = $true }
}
Ensure-Browse

# What has already been sent: NAME|lastWriteTicks
$sent = @{}
if (Test-Path $State) { Get-Content $State | ForEach-Object { $p = $_ -split '\|'; if ($p.Count -eq 2) { $sent[$p[0]] = $p[1] } } }
$retryAt = @{}
$tries = @{}
$waitLogged = @{}
# Safe on several PCs: only fresh posts are sent, each at most 3 tries, then it stops.
$FreshMinutes = 10
$MaxTries = 3
function Mark-Done($target, $stamp) {
  $script:sent[$target] = $stamp; $script:retryAt.Remove($target); $script:tries.Remove($target)
  $script:sent.GetEnumerator() | ForEach-Object { "$($_.Key)|$($_.Value)" } | Set-Content $State
}

function Is-Ready($f) {   # finished writing: untouched for 2 s and not locked
  if (((Get-Date) - $f.LastWriteTime).TotalSeconds -lt 2) { return $false }
  # Readers (Explorer preview, antivirus, indexer) are fine; only wait while something is still writing
  try { $s = [IO.File]::Open($f.FullName, 'Open', 'Read', 'Read'); $s.Close(); return $true }
  catch { if (-not $script:waitLogged[$f.Name]) { Log "WAIT  $($f.Name) is still open for writing by another program"; $script:waitLogged[$f.Name] = $true }; return $false }
}
# FTP login, read once from rclone's config (password stored obscured, revealed here in memory only)
$cfg = (& $Rclone --config $Conf config dump | Out-String | ConvertFrom-Json).$Name
$FtpHost = $cfg.host
$FtpPort = if ($cfg.port) { $cfg.port } else { 21 }
$FtpUser = if ($cfg.user) { $cfg.user } else { "anonymous" }
$FtpPass = if ($cfg.pass) { (& $Rclone reveal $cfg.pass | Out-String).Trim() } else { "" }

function Ftp($method, $target, [byte[]] $bytes) {
  $req = [Net.FtpWebRequest]::Create("ftp://$FtpHost`:$FtpPort/$target")
  $req.Method      = $method
  $req.Credentials = New-Object Net.NetworkCredential($FtpUser, $FtpPass)
  $req.UsePassive  = $true; $req.UseBinary = $true; $req.KeepAlive = $false
  $req.Timeout     = 30000; $req.ReadWriteTimeout = 30000
  if ($bytes) {
    $req.ContentLength = $bytes.Length
    $st = $req.GetRequestStream(); $st.Write($bytes, 0, $bytes.Length); $st.Close()
  }
  $resp = $req.GetResponse(); $d = $resp.StatusDescription; $resp.Close(); return $d
}
function Send($path, $target) {
  # One plain FTP STOR straight to the final name: no temp file, no rename, no read-back.
  try {
    $bytes = [IO.File]::ReadAllBytes($path)
    $script:out = Ftp ([Net.WebRequestMethods+Ftp]::UploadFile) $target $bytes
    return $true
  } catch { $script:out = $_.Exception.Message; return $false }
}
function Remove-OnMachine($target) {
  try { Ftp ([Net.WebRequestMethods+Ftp]::DeleteFile) $target $null | Out-Null; Log "DELETED old $target on machine" }
  catch { Log "NOTE  could not delete old $target on machine: $($_.Exception.Message)" }
}

while ($true) {
  try {
  Ensure-Browse
  foreach ($f in Get-ChildItem -LiteralPath $PostFolder -File -ErrorAction SilentlyContinue) {
    $target = $f.Name.ToUpper()
    if ($target -notmatch $Allowed) { continue }          # skips .bak, .tmp, etc.
    $stamp = "$($f.LastWriteTimeUtc.Ticks)"
    if ($sent[$target] -eq $stamp) { continue }
    if ($retryAt[$target] -and (Get-Date) -lt $retryAt[$target]) { continue }
    # A file not saved in the last few minutes is not a new post (PC was off, file copied
    # or synced in, old version restored). Never push it over the machine's program.
    if (((Get-Date) - $f.LastWriteTime).TotalMinutes -gt $FreshMinutes) {
      Mark-Done $target $stamp
      Log "SKIP  $target was last saved $($f.LastWriteTime), not a new post. Re-post it from Fusion to send it."
      continue
    }
    if (-not (Is-Ready $f)) { continue }

    # The C00 answers "transfer complete" to an upload over an existing program
    # but keeps the old one, so delete the machine's copy first, then send.
    Remove-OnMachine $target
    Start-Sleep -Milliseconds 500
    $ok = Send $f.FullName $target
    if ($ok) {
      Mark-Done $target $stamp
      $waitLogged.Remove($f.Name)
      Log "SENT  $target ($([math]::Round($f.Length/1KB)) KB)"
    } else {
      $tries[$target] = 1 + [int]$tries[$target]
      if ($tries[$target] -ge $MaxTries) {
        Mark-Done $target $stamp
        Log "GAVE UP $target after $MaxTries tries. Check the machine, then re-post it from Fusion. $($script:out)"
      } else {
        $retryAt[$target] = (Get-Date).AddSeconds(20)
        Log "FAIL  $target (try $($tries[$target]) of $MaxTries), retrying in 20 s. $($script:out)"
      }
    }
  }
  } catch { Log "ERROR $($_.Exception.Message)" }
  # Fusion's .bak copies live on the PC only; tidy them after a day
  Get-ChildItem -LiteralPath $PostFolder -Filter *.bak -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } | Remove-Item -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 1
}
'@ | Set-Content -Path $Uploader -Encoding UTF8

# Files already in the posting folder count as sent, so the first start doesn't re-send old ones
$State = Join-Path $Home_ "sent-$Name.txt"
if (-not (Test-Path $State)) {
  @(Get-ChildItem -LiteralPath $PostFolder -File | ForEach-Object { "$($_.Name.ToUpper())|$($_.LastWriteTimeUtc.Ticks)" }) |
    Set-Content $State
}

# ---------------------------------------------------------------- 6. auto-start
Step "Adding SpeedioDrive-$Name to your Startup folder"
$psArgs = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Uploader`" " +
          "-Name $Name -PostFolder `"$PostFolder`" -DriveLetter $DriveLetter -BrowseLetter `"$BrowseLetter`""
$ws  = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut($Shortcut)
$lnk.TargetPath       = $PS
$lnk.Arguments        = $psArgs
$lnk.WorkingDirectory = $Home_
$lnk.WindowStyle      = 7
$lnk.Description      = "Speedio posting drive $DriveLetter`: and browse drive $BrowseLetter`:"
$lnk.Save()

Step "Starting it now"
Start-Process -WindowStyle Hidden -FilePath $PS -ArgumentList $psArgs
Restart-Others
for ($k = 0; $k -lt 15 -and -not (Test-Path "$DriveLetter`:\"); $k++) { Start-Sleep -Seconds 1 }

if (Test-Path "$DriveLetter`:\") {
  Write-Host "`nDone." -ForegroundColor Green
  Write-Host "  Post from Fusion to $DriveLetter`:\ and it reaches the machine in a few seconds (same O-number is overwritten)."
  if ($BrowseLetter) { Write-Host "  $BrowseLetter`:\ shows what's on the machine (read-only)." }
  Write-Host "  Upload log: $Home_\uploader-$Name.log"
} else {
  Write-Warning "Drive $DriveLetter`: did not appear. See $Home_\uploader-$Name.log"
}
