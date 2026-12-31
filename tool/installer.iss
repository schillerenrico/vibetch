; Installationsprogramm für Windows, aufgerufen von tool/build_installer.ps1.
; Eine neuere Fassung aktualisiert die vorhandene Installation.
[Setup]
; Nie ändern, daran erkennt Windows die vorhandene Installation.
AppId={{9CC8391F-7EDB-4B72-9394-7B60919BAADA}
AppName=Vibetch
AppVersion={#Version}
AppVerName=Vibetch {#Version}
VersionInfoVersion={#FileVersion}
; Pro Benutzer, dadurch ohne Administratorrechte.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Vibetch
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\vibetch.exe
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
; Schließt eine laufende App vor dem Aktualisieren.
CloseApplications=force
RestartApplications=no
OutputDir={#OutputDir}
OutputBaseFilename=vibetch-setup

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"

[InstallDelete]
; Reste der alten Fassung. Einstellungen liegen in %APPDATA% und bleiben.
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Vibetch"; Filename: "{app}\vibetch.exe"
Name: "{autodesktop}\Vibetch"; Filename: "{app}\vibetch.exe"; Tasks: desktopicon

[UninstallDelete]
; Vorschaubilder der zuletzt geöffneten Bilder. Die Einstellungen bleiben.
Type: filesandordirs; Name: "{userappdata}\de.vibetch\vibetch\recent"

[Registry]
; Fensterplatz, den die App selbst einträgt.
Root: HKCU; Subkey: "Software\Vibetch"; Flags: dontcreatekey uninsdeletekey

[Run]
Filename: "{app}\vibetch.exe"; Description: "{cm:LaunchProgram,Vibetch}"; Flags: nowait postinstall skipifsilent
