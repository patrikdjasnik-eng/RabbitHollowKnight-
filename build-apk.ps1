# Windows PowerShell 5.1 / PowerShell 7
[CmdletBinding()]
param([string]$SdkRoot = "$env:LOCALAPPDATA\Android\Sdk", [string]$JavaHome = $env:JAVA_HOME, [string]$Gradle = '', [switch]$InstallSdkPackages)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$out = Join-Path $root 'releases'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = Join-Path $out "build-$stamp.log"
function Invoke-Checked {
 param([string]$Exe,[string[]]$Arguments)
 Write-Host ">> $Exe $($Arguments -join ' ')" -ForegroundColor Cyan
 & $Exe @Arguments
 if ($LASTEXITCODE -ne 0) { throw "Command failed ($LASTEXITCODE): $Exe" }
}
Start-Transcript -Path $log | Out-Null
try {
 if (!(Test-Path (Join-Path $root 'beyond.html'))) { throw 'Missing beyond.html. Run from the feature/beyond-the-hollow checkout.' }
 if (!$JavaHome) {
  $studio = Join-Path $env:ProgramFiles 'Android\Android Studio\jbr'
  if (Test-Path "$studio\bin\java.exe") { $JavaHome = $studio }
 }
 if (!$JavaHome -or !(Test-Path "$JavaHome\bin\java.exe")) { throw 'Install JDK 17 (winget install EclipseAdoptium.Temurin.17.JDK), then set JAVA_HOME or pass -JavaHome.' }
 $env:JAVA_HOME = $JavaHome
 $env:ANDROID_HOME = $SdkRoot
 $env:ANDROID_SDK_ROOT = $SdkRoot
 $env:Path = "$JavaHome\bin;$env:Path"
 Invoke-Checked "$JavaHome\bin\java.exe" @('-version')
 $sdkmanager = Join-Path $SdkRoot 'cmdline-tools\latest\bin\sdkmanager.bat'
 $signer = Join-Path $SdkRoot 'build-tools\35.0.0\apksigner.bat'
 $platform = Join-Path $SdkRoot 'platforms\android-35\android.jar'
 if (!(Test-Path $platform) -or !(Test-Path $signer)) {
  if (!$InstallSdkPackages) { throw 'Install Android SDK Platform 35 and Build Tools 35.0.0 in Android Studio SDK Manager, or rerun with -InstallSdkPackages.' }
  if (!(Test-Path $sdkmanager)) { throw 'Install Android SDK Command-line Tools (latest) in Android Studio SDK Manager first.' }
  Invoke-Checked $sdkmanager @("--sdk_root=$SdkRoot",'--licenses')
  Invoke-Checked $sdkmanager @("--sdk_root=$SdkRoot",'platforms;android-35','build-tools;35.0.0')
 }
 if (!$Gradle) {
  $cache = Join-Path $env:LOCALAPPDATA 'RabbitHollowBuild'
  New-Item -ItemType Directory -Force -Path $cache | Out-Null
  $Gradle = Join-Path $cache 'gradle-8.9\bin\gradle.bat'
  if (!(Test-Path $Gradle)) {
   $zip = Join-Path $cache "gradle-8.9-$stamp.zip"
   $url = 'https://services.gradle.org/distributions/gradle-8.9-bin.zip'
   $expected = (Invoke-RestMethod "$url.sha256").Trim()
   if ($expected -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid Gradle checksum response.' }
   Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip
   if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $expected) { throw 'Gradle SHA256 mismatch.' }
   Expand-Archive -LiteralPath $zip -DestinationPath $cache -Force
   Remove-Item -LiteralPath $zip
  }
 }
 Invoke-Checked $Gradle @('-p',(Join-Path $root 'android'),':app:assembleDebug','--no-daemon')
 $apk = Join-Path $root 'android\app\build\outputs\apk\debug\app-debug.apk'
 if (!(Test-Path $apk) -or (Get-Item $apk).Length -eq 0) { throw 'APK not generated.' }
 Invoke-Checked $signer @('verify','--verbose',$apk)
 $dest = Join-Path $out "RabbitHollowKnight-alpha-$stamp.apk"
 Copy-Item -LiteralPath $apk -Destination $dest
 Get-FileHash -LiteralPath $dest -Algorithm SHA256 | Format-List
 Write-Host "APK: $dest" -ForegroundColor Green
} catch {
 Write-Host $_ -ForegroundColor Red
 throw
} finally {
 Stop-Transcript | Out-Null
 Write-Host "Log: $log"
}
