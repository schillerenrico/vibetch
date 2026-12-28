# Macht aus einem gebauten Windows-Ordner eine Installationsdatei.
# Wird von tool\release.ps1 aufgerufen. Inno Setup liegt portabel in build\innosetup.
param(
    [Parameter(Mandatory)][string]$SourceDir,
    [Parameter(Mandatory)][string]$OutputDir,
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$FileVersion
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = Split-Path $PSScriptRoot
$inno = "$root\build\innosetup"
$iscc = "$inno\tools\ISCC.exe"

if (-not (Test-Path $iscc)) {
    New-Item -ItemType Directory -Force $inno | Out-Null
    Invoke-WebRequest 'https://api.nuget.org/v3-flatcontainer/tools.innosetup/6.7.3/tools.innosetup.6.7.3.nupkg' -OutFile "$inno\inno.zip" -UseBasicParsing
    Expand-Archive "$inno\inno.zip" $inno -Force
}
foreach ($file in 'ISCC.exe', 'ISCmplr.dll') {
    $signature = Get-AuthenticodeSignature "$inno\tools\$file"
    if ($signature.Status -ne 'Valid') { throw "Signatur von $file ist ungueltig: $($signature.Status)" }
}

# Laufzeit von Visual C++ beilegen, sie fehlt auf manchen PCs.
$crt = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\*.CRT", "$env:ProgramFiles\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\*.CRT" -Directory -ErrorAction SilentlyContinue | Select-Object -Last 1
if (-not $crt) { throw 'Visual-C++-Laufzeit nicht gefunden (Visual Studio Build Tools).' }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') { Copy-Item "$($crt.FullName)\$dll" $SourceDir }

$source = (Resolve-Path $SourceDir).Path
$output = (Resolve-Path $OutputDir).Path
# Virenscanner sperren die frische Datei manchmal kurz, dann hilft ein neuer Versuch.
for ($try = 1; $try -le 5; $try++) {
    & $iscc /Qp "/DVersion=$Version" "/DFileVersion=$FileVersion" "/DSourceDir=$source" "/DOutputDir=$output" "$PSScriptRoot\installer.iss"
    if (-not $LASTEXITCODE) { return }
    Remove-Item "$output\vibetch-setup.exe" -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
}
throw 'Installationsdatei fehlgeschlagen'
