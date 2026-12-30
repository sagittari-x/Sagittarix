; SagittWidgets — Windows installer (Inno Setup 6). Part of Sagittarix.
; Build with tool/build_installer.ps1, which builds the app first.
; Installs per user (no admin rights) into %LOCALAPPDATA%\Programs\SagittWidgets.

#define AppName "SagittWidgets"
; AppVersion comes from pubspec.yaml via build_installer.ps1 (/DAppVersion=...).
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppExe "sagitt_widgets.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{8DAA0E03-8056-464F-92EA-C52A8CE9E40D}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Sagittarix
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\installer
OutputBaseFilename=SagittWidgetsSetup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The widgets have no window an installer could close politely, and nothing to lose.
CloseApplications=force

[Tasks]
Name: "autostart"; Description: "Start SagittWidgets when I sign in"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; Visual C++ runtime next to the app, in case the system lacks it.
Source: "{sys}\msvcp140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"

[Registry]
; Same value the tray's "Start with Windows" toggles.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "SagittWidgets"; ValueData: """{app}\{#AppExe}"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\{#AppExe}"; Description: "Start SagittWidgets"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}"
; Your data in %APPDATA%\Sagittarix is kept on uninstall.
