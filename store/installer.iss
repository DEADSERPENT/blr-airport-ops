; Inno Setup script for the direct-download installer. Built by tools/build_store.ps1 (passes the /D values).
; The player chooses the install folder; the game then appears in Settings > Apps > Installed apps and in Control Panel.
#ifndef AppVersion
  #define AppVersion "1.1.0"
#endif
#ifndef SourceExe
  #error SourceExe not set
#endif
#ifndef RepoRoot
  #error RepoRoot not set
#endif
#ifndef OutDir
  #define OutDir "."
#endif

[Setup]
AppId={{8C1B4F5E-3A52-4E0B-9D6A-2B7E5C0D91A4}
AppName=BLR Airport Ops
AppVersion={#AppVersion}
AppVerName=BLR Airport Ops {#AppVersion}
AppPublisher=Deadserpent Studios
AppCopyright=Copyright (c) 2026 Deadserpent Studios
VersionInfoVersion={#AppVersion}.0
VersionInfoCompany=Deadserpent Studios
VersionInfoDescription=BLR Airport Ops Setup
VersionInfoProductName=BLR Airport Ops
DefaultDirName={autopf}\Deadserpent Studios\BLR Airport Ops
DefaultGroupName=Deadserpent Studios
DisableDirPage=no
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile={#RepoRoot}\icon.ico
UninstallDisplayIcon={app}\icon.ico
UninstallDisplayName=BLR Airport Ops
OutputDir={#OutDir}
OutputBaseFilename=BLR-Airport-Ops-{#AppVersion}-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"; Flags: unchecked

[Files]
Source: "{#SourceExe}"; DestDir: "{app}"; DestName: "BLR Airport Ops.exe"; Flags: ignoreversion
Source: "{#RepoRoot}\icon.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoRoot}\store\HOW_TO_PLAY.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\BLR Airport Ops"; Filename: "{app}\BLR Airport Ops.exe"; IconFilename: "{app}\icon.ico"
Name: "{group}\How to play"; Filename: "{app}\HOW_TO_PLAY.txt"
Name: "{group}\Uninstall BLR Airport Ops"; Filename: "{uninstallexe}"
Name: "{autodesktop}\BLR Airport Ops"; Filename: "{app}\BLR Airport Ops.exe"; IconFilename: "{app}\icon.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\BLR Airport Ops.exe"; Description: "Play BLR Airport Ops now"; Flags: nowait postinstall skipifsilent

[Messages]
FinishedLabel=BLR Airport Ops is installed.%n%nYour profiles and progress are saved separately, in %APPDATA%\Deadserpent Studios\BLR Airport Ops, so updating or reinstalling never loses them.

[Code]
// On uninstall, ask whether to remove the saved profiles too (default: keep them).
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  SaveDir: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    SaveDir := ExpandConstant('{userappdata}\Deadserpent Studios\BLR Airport Ops');
    if DirExists(SaveDir) then
      if MsgBox('Also delete your saved profiles and progress?' + #13#10 + SaveDir, mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(SaveDir, True, True, True);
  end;
end;
