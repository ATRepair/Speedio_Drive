<#
.SYNOPSIS  Removes Speedio drives set up by Install-SpeedioDrive.ps1. Nothing on the machines is touched.
.EXAMPLE   powershell -ExecutionPolicy Bypass -File .\Uninstall-SpeedioDrive.ps1 -Name Speedio
           -Name ALL removes every machine. With no -Name it lists the machines and asks.
           When no machines are left, rclone and the saved logins are deleted too.
           WinFsp and the posting folders (C:\SpeedioPost...) are left alone.
#>
param([string] $Name = "", [string] $DriveLetter = "", [switch] $All)   # -DriveLetter is used only for a machine not listed; -All is accepted and ignored
$Home_   = Join-Path $env:LOCALAPPDATA "SpeedioDrive"
$Startup = [Environment]::GetFolderPath("Startup")
$Rclone  = Join-Path $Home_ "rclone.exe"
$Conf    = Join-Path $Home_ "rclone.conf"

function Get-Installed {
  @(Get-ChildItem $Startup -Filter "SpeedioDrive-*.lnk" -ErrorAction SilentlyContinue | ForEach-Object {
    $a = (New-Object -ComObject WScript.Shell).CreateShortcut($_.FullName).Arguments
    [pscustomobject]@{
      Name   = $_.BaseName.Substring(13)
      Drive  = [regex]::Match($a, '-DriveLetter (\w)').Groups[1].Value.ToUpper()
      Browse = [regex]::Match($a, '-BrowseLetter "(\w?)"').Groups[1].Value.ToUpper()
      Folder = [regex]::Match($a, '-PostFolder "([^"]+)"').Groups[1].Value
      Link   = $_.FullName }
  })
}

$installed = Get-Installed
if (-not $Name) {
  if ($installed.Count -eq 0) { Write-Host "No Speedio machines are set up on this PC."; exit 0 }
  Write-Host "Machines set up on this PC:"
  $installed | ForEach-Object {
    $b = if ($_.Browse) { "$($_.Browse):" } else { "none" }
    Write-Host ("  {0,-12} posting {1}:   browse {2}   folder {3}" -f $_.Name, $_.Drive, $b, $_.Folder)
  }
  $Name = (Read-Host "Name of the machine to remove, or ALL").Trim()
  if (-not $Name) { Write-Host "Nothing removed."; exit 0 }
}
$targets = if ($Name -eq "ALL") { $installed } else { @($installed | Where-Object { $_.Name -eq $Name }) }
if ($targets.Count -eq 0 -and $Name -ne "ALL") {
  # Not in Startup (half-finished install): still clean up by name
  $targets = @([pscustomobject]@{ Name = $Name; Drive = $DriveLetter.TrimEnd(':').ToUpper(); Browse = ""; Folder = ""; Link = "" })
}

foreach ($t in $targets) {
  $n = $t.Name
  if ($t.Link) { Remove-Item $t.Link -Force -ErrorAction SilentlyContinue }
  try { Unregister-ScheduledTask -TaskName "SpeedioDrive-$n" -Confirm:$false -ErrorAction Stop } catch { }
  $pidFile = Join-Path $Home_ "uploader-$n.pid"
  if (Test-Path $pidFile) {
    $id = [int](Get-Content $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($id -and $id -ne $PID) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
  }
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*SpeedioUploader.ps1*-Name $n *" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Get-CimInstance Win32_Process -Filter "Name='rclone.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*`"$n`:*" -or $_.CommandLine -like "* $n`:*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  if ($t.Drive -and ((cmd /c subst) -join "`n") -match "(?m)^$($t.Drive):\\") { cmd /c "subst $($t.Drive): /D" | Out-Null }
  Remove-Item (Join-Path $Home_ "sent-$n.txt"), (Join-Path $Home_ "*-$n.log*"), $pidFile -Force -ErrorAction SilentlyContinue
  if (Test-Path $Rclone) { & $Rclone --config $Conf config delete $n 2>$null }
  Write-Host "Removed $n."
}

if ((Get-Installed).Count -eq 0) {
  # Nothing left: stop any rclone this kit started and delete its folder
  Get-Process rclone -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Home_*" } |
    Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep 1
  Remove-Item $Home_ -Recurse -Force -ErrorAction SilentlyContinue
  Write-Host "No machines left on this PC; removed rclone and the saved logins."
}
