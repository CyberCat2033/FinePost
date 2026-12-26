; FinePost per-user installer (Inno Setup 6). Built by .github/workflows/ci.yml:
;   ISCC.exe /DAppVersion=X.Y.Z /DSourceDir=<bundle> /DOutputDir=<dist> packaging\windows\finepost.iss
; Silent update from the app (closes the running app, relaunches it afterwards):
;   finepost-X.Y.Z-windows-x64-setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /relaunch=1
; User data (%APPDATA%, %LOCALAPPDATA% outside {app}) is never removed by the uninstaller.

#ifndef AppVersion
  #error AppVersion is required
#endif
#ifndef SourceDir
  #error SourceDir is required
#endif
#ifndef OutputDir
  #define OutputDir "."
#endif

#define AppName "FinePost"
#define AppExe "finepost_desktop.exe"

[Setup]
; Stable AppId: never change it, otherwise upgrades install side by side.
AppId={{4A43C375-B11B-427B-BD4B-DFF02706DFFD}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=FinePost
AppPublisherURL=https://github.com/CyberCat2033/FinePost
AppSupportURL=https://github.com/CyberCat2033/FinePost/issues
AppUpdatesURL=https://github.com/CyberCat2033/FinePost/releases
#ifndef NumericVersion
  #define NumericVersion AppVersion
#endif
VersionInfoVersion={#NumericVersion}.0
VersionInfoProductVersion={#NumericVersion}
; Per-user install without UAC: {autopf} resolves to %LOCALAPPDATA%\Programs.
PrivilegesRequired=lowest
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
UsePreviousAppDir=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; The app holds this mutex while running. Together with
; the Restart Manager it prevents replacing files of a running instance.
AppMutex=Local\FinePostDesktopRunning
CloseApplications=yes
RestartApplications=no
SetupIconFile=..\..\apps\desktop\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
OutputDir={#OutputDir}
OutputBaseFilename=finepost-{#AppVersion}-windows-x64-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=auto
[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

; Let Setup replace the files it owns and keep its rollback information.
; The chosen directory may contain unrelated files, even on first install.
[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "\install-kind"; Flags: ignoreversion recursesubdirs createallsubdirs
; Tells the app it was installed by this installer (update = run the next setup).
Source: "install-kind"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: RelaunchRequested

; No [UninstallDelete] for user data on purpose: the encrypted workspace,
; tokens and settings outside {app} survive uninstall and reinstall.

[Code]
function RelaunchRequested: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:relaunch|0}') = '1');
end;
