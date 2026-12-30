; SagittBrowser - Windows installer (Inno Setup 6). Part of Sagittarix.
; Build with tool/build_installer.ps1, which builds the app first.
; Installs per user (no admin rights) into %LOCALAPPDATA%\Programs\SagittBrowser.

#define AppName "SagittBrowser"
; AppVersion comes from pubspec.yaml via build_installer.ps1 (/DAppVersion=...).
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppExe "sagitt_browser.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{A30F2775-15BB-47E1-BF2F-25B8FCC2B8C9}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Sagittarix
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\installer
OutputBaseFilename=SagittBrowserSetup-{#AppVersion}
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

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; Visual C++ runtime next to the app, in case the system lacks it.
Source: "{sys}\msvcp140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion
Source: "{sys}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: external skipifsourcedoesntexist ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Start {#AppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}"
; Your data in %APPDATA%\Sagittarix is kept on uninstall.
