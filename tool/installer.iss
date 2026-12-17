; Inno Setup script for ClipKit. Builds a single Windows installer exe
; out of the release build folder (run tool\bundle_release.ps1 first).
;
; Usage:
;   & "C:\Users\redub\AppData\Local\Programs\Inno Setup 6\ISCC.exe" tool\installer.iss
;
; Output lands in dist\ClipKitSetup.exe (relative to the project root).

#define MyAppName "ClipKit"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "ClipKit"
#define MyAppExeName "clipkit.exe"
#define ReleaseDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{B1E2B6A0-6A9C-4B6E-9C9D-7C9C6D8F6C1A}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
OutputDir=..\dist
OutputBaseFilename=ClipKitSetup
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
