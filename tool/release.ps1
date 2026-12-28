# Baut den aktuellen Stand zum Testen: bin\vibetch-setup.exe, mit -Apk auch bin\vibetch.apk.
# Vorhandene Dateien werden ersetzt.
# Aufruf: powershell -ExecutionPolicy Bypass -File tool\release.ps1 [-Apk]
param([switch]$Apk)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)

if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+[^+\s]*)') { throw 'Keine Version in pubspec.yaml' }
$version = $Matches[1]

# Ohne Klartextnamen und Pfade dieses PCs in der App; die Zuordnung für
# Fehlerberichte bleibt in build\symbols.
$compact = '--obfuscate', '--split-debug-info=build\symbols'

flutter build windows --release @compact
if ($LASTEXITCODE) { throw 'Windows-Build fehlgeschlagen' }
New-Item -ItemType Directory -Force bin | Out-Null
& "$PSScriptRoot\build_installer.ps1" -SourceDir build\windows\x64\runner\Release -OutputDir bin -Version $version -FileVersion "$(($version -split '-')[0]).0"
Write-Host "Fertig: bin\vibetch-setup.exe ($version)"

if ($Apk) {
    flutter build apk --release @compact --split-per-abi --target-platform android-arm64
    if ($LASTEXITCODE) { throw 'Android-Build fehlgeschlagen' }
    Copy-Item build\app\outputs\flutter-apk\app-arm64-v8a-release.apk bin\vibetch.apk -Force
    Write-Host "Fertig: bin\vibetch.apk ($version)"
}
