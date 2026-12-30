; sagitt.puppy — Windows installer (Inno Setup 6). Part of Sagittarix.
; Build with tool/build_installer.ps1, which builds the app first.
; Installs per user (no admin rights) into %LOCALAPPDATA%\Programs\sagitt.puppy.
; The AppId is unchanged from the "Good Boy" builds, so an update installs
; over the old copy (same folder) instead of next to it.

#define AppName "sagitt.puppy"
; AppVersion comes from pubspec.yaml via build_installer.ps1 (/DAppVersion=...).
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppExe "sagitt_puppy.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{6D3B7F1E-9C1A-4B7E-9E2A-6F0B5C3D9A11}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Sagittarix
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\installer
OutputBaseFilename=SagittPuppySetup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked
Name: "autostart"; Description: "Start sagitt.puppy hidden in the tray when I sign in"; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; Visual C++ runtime next to the app, in case the system lacks it.
Source: "{sys}\msvcp140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion

[InstallDelete]
; Leftovers from the builds named "Good Boy".
Type: files; Name: "{app}\boy_trainer.exe"
Type: files; Name: "{autoprograms}\Good Boy.lnk"
Type: files; Name: "{autodesktop}\Good Boy.lnk"

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "SagittPuppy"; ValueData: """{app}\{#AppExe}"" --background"; Flags: uninsdeletevalue; Tasks: autostart
; Sign-in entry of the old "Good Boy" builds.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "GoodBoy"; Flags: deletevalue

[Run]
Filename: "{app}\{#AppExe}"; Description: "Start sagitt.puppy"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}"
; Your data in %APPDATA%\Sagittarix (and older %APPDATA%\GoodBoy) is kept on uninstall.
