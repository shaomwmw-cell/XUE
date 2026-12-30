param([int]$Port=5582,[string]$Avd='Ward30b',[string]$GPU='host')
$ErrorActionPreference='Stop'
# 双机同屏对照录像：在 emu.ps1 起的 Ward30(5580) 之外再起一个独立实例。
$root=Join-Path $PSScriptRoot 'emutest'
$env:ANDROID_HOME="$root\sdk"
$env:ANDROID_SDK_ROOT=$env:ANDROID_HOME
$env:ANDROID_EMULATOR_HOME="$root\avdhome"
$env:ANDROID_AVD_HOME="$root\avdhome\avd"
$env:ANDROID_USER_HOME="$root\avdhome"
$env:ANDROID_EMULATOR_USE_SYSTEM_LIBS='1'
$env:ANDROID_EMULATOR_WAIT_TIME_BEFORE_KILL='15'
$emu="$root\sdk\emulator\emulator.exe"
$adb="$PSScriptRoot\..\sdk\platform-tools\adb.exe"
$sys="system-images\android-30\google_apis\x86_64"
if (!(Test-Path "$root\sdk\$sys\system.img")){throw 'Wait until system.img extracted'}
if (Get-NetTCPConnection -LocalPort $Port,($Port+1) -State Listen -ErrorAction Ignore){throw "port $Port occupied"}
$base="$env:ANDROID_AVD_HOME\Ward30.avd\config.ini"
if (!(Test-Path $base)){throw 'run emu.ps1 first (Ward30.avd missing)'}
$avd="$env:ANDROID_AVD_HOME\$Avd.avd"
New-Item -ItemType Directory -Force -Path $avd | Out-Null
$iniText = "avd.ini.encoding=UTF-8`r`npath=$avd`r`ntarget=android-30`r`n"
[System.IO.File]::WriteAllText("$env:ANDROID_AVD_HOME\$Avd.ini", $iniText, (New-Object System.Text.UTF8Encoding($false)))
$cfg = Get-Content -LiteralPath $base
$cfg = $cfg | ForEach-Object {
  if ($_ -match '^AvdId=') { "AvdId=$Avd" }
  elseif ($_ -match '^hw.gpu.mode=') { "hw.gpu.mode=$GPU" }
  else { $_ }
}
[System.IO.File]::WriteAllLines("$avd\config.ini", [string[]]$cfg, [System.Text.Encoding]::ASCII)
$serial="emulator-$Port"
$ea=@('-avd',$Avd,'-port',"$Port",'-no-window','-no-snapshot','-no-boot-anim','-no-audio','-no-metrics','-gpu',$GPU,'-accel','on','-memory','1792','-cores','3','-camera-back','none','-camera-front','none','-dns-server','223.5.5.5,8.8.8.8')
$p=Start-Process -FilePath $emu -ArgumentList $ea -WorkingDirectory $root -RedirectStandardOutput "$root\start_$Avd.log" -RedirectStandardError "$root\err_$Avd.log" -PassThru -WindowStyle Hidden
"started process $($p.Id) for $serial"
$ErrorActionPreference='Continue'
for($i=0;$i -lt 100;$i++){
 Start-Sleep 3
 if($p.HasExited){"Launcher exited: $($p.ExitCode)";break}
 if((& $adb -s $serial shell getprop sys.boot_completed 2>$null) -match '^1') {
  "Boot OK $serial"
  & $adb -s $serial shell wm dismiss-keyguard
  & $adb -s $serial shell settings put system screen_off_timeout 1800000
  exit 0
 }
}
gc "$root\start_$Avd.log" -tail 16
gc "$root\err_$Avd.log" -tail 6
exit 1
