[CmdletBinding()]
param(
  [string]$Compiler,
  [string]$Runtime,
  [string]$Bundle,
  [string]$PreviousBundle,
  [switch]$SmokeTest
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath "$PSScriptRoot\..\..").Path
$scriptPath = Join-Path $PSScriptRoot 'pocket_time.nsi'
if (!$Compiler) {
  $Compiler = @(
    (Get-Command makensis.exe -ErrorAction SilentlyContinue).Source
    "$root\.cache\nsis-compiler\makensis.exe"
    "C:\Program Files (x86)\NSIS\makensis.exe"
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
}
if (!$Compiler) { throw 'NSIS 3 is required. Supply -Compiler with the path to makensis.exe.' }
if (!$Runtime) {
  $vswhere = 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe'
  $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  $Runtime = (Get-ChildItem -Path "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
    Where-Object { Test-Path -LiteralPath "$($_.FullName)\vcruntime140_1.dll" } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}
if (!$Runtime) { throw 'Supply the x64 Visual C++ redistributable CRT directory with -Runtime.' }
if (!$Bundle) {
  Push-Location $root
  try {
    & fvm flutter build windows --release --no-pub
    if ($LASTEXITCODE) { throw 'Flutter build failed' }
  } finally { Pop-Location }
  $Bundle = Join-Path $root 'build\windows\x64\runner\Release'
}
function New-PocketInstaller([string]$Source, [string]$OutputDir, [string]$TestId) {
  $Source = (Resolve-Path -LiteralPath $Source).Path
  foreach ($item in @('pocket_time.exe', 'flutter_windows.dll', 'file_selector_windows_plugin.dll', 'data\app.so', 'data\icudtl.dat', 'data\flutter_assets\AssetManifest.bin')) {
    if (!(Test-Path -LiteralPath (Join-Path $Source $item) -PathType Leaf)) { throw "Missing $item in release bundle" }
  }
  $version = (Get-Item -LiteralPath "$Source\pocket_time.exe").VersionInfo.ProductVersion.Split('+')[0]
  if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "Invalid version $version" }
  $file = Join-Path $OutputDir "PocketTime-$version-windows-x64.exe"
  $options = @('/INPUTCHARSET','UTF8','/V2',"/DSOURCE=$Source","/DRUNTIME=$Runtime","/DVERSION=$version","/DOUTPUT=$file")
  if ($TestId) { $options += @("/DTESTROOT=$OutputDir","/DTESTID=$TestId") }
  & $Compiler @options $scriptPath | Out-Host
  if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $file)) { throw "NSIS build failed for $version" }
  return $file
}
function Invoke-PocketSetup([string]$Installer, [string]$Options = '/S') {
  $process = Start-Process -FilePath $Installer -ArgumentList $Options -PassThru -Wait -WindowStyle Hidden
  if ($process.ExitCode -ne 0) { throw "Setup failed with code $($process.ExitCode)" }
}
$dist = (New-Item -ItemType Directory -Force -Path "$root\dist").FullName
$package = New-PocketInstaller $Bundle $dist ''
Get-FileHash -LiteralPath $package | Format-List
if (!$SmokeTest) { return }

# Separate install path, shortcut and HKCU key. The real game is never started.
$id = [guid]::NewGuid().ToString('N')
$work = (New-Item -ItemType Directory -Path "$root\.cache\install-$id").FullName
$app = Join-Path $work 'Pocket Time'
$key = "HKCU:\Software\dev.h0ng95\PocketTimeInstallerTest\$id"
$shortcut = Join-Path $work 'Pocket Time.lnk'
$sentinel = Join-Path $work 'pocket-time.db'
Set-Content -LiteralPath $sentinel -Value $id
$original = (Get-FileHash -LiteralPath $sentinel).Hash
if (!$PreviousBundle) { $PreviousBundle = $Bundle }
foreach ($source in @($PreviousBundle, $Bundle)) {
  $setup = New-PocketInstaller $source $work $id
  $upgrade = Test-Path -LiteralPath "$app\app\.pocket-time"
  if ($upgrade) { Invoke-PocketSetup $setup '/S /UPDATE' } else { Invoke-PocketSetup $setup }
  $version = (Get-Item -LiteralPath "$source\pocket_time.exe").VersionInfo.ProductVersion.Split('+')[0]
  if ($upgrade) {
    if ((Get-Content -LiteralPath "$work\restarted" -Raw) -ne $version) { throw 'Update did not request relaunch' }
  } elseif (Test-Path -LiteralPath "$work\restarted") { throw 'Silent install unexpectedly requested relaunch' }
  if ((Get-ItemProperty -LiteralPath $key).DisplayVersion -ne $version -or !(Test-Path -LiteralPath $shortcut)) {
    throw 'Missing registration or shortcut'
  }
  foreach ($file in @('pocket_time.exe', 'data\app.so', 'flutter_windows.dll', 'data\flutter_assets\AssetManifest.bin')) {
    if ((Get-FileHash -LiteralPath "$app\app\$file").Hash -ne (Get-FileHash -LiteralPath "$source\$file").Hash) {
      throw "Installed file mismatch $file"
    }
  }
  if ((Get-FileHash -LiteralPath $sentinel).Hash -ne $original) { throw 'Data changed' }
  Write-Output "Installed and verified $version"
}
Invoke-PocketSetup "$app\Uninstall.exe"
if ((Test-Path -LiteralPath $key) -or (Test-Path -LiteralPath $shortcut) -or (Test-Path -LiteralPath "$app\app") -or
    (Get-FileHash -LiteralPath $sentinel).Hash -ne $original) { throw 'Uninstall check failed' }
Write-Output 'Isolated install, update, uninstall and data preservation checks passed.'
