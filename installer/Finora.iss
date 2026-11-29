#ifndef ReleaseVersion
  #error ReleaseVersion must be supplied
#endif
#ifndef BundleDir
  #error BundleDir must be supplied
#endif
#ifndef ReleaseDir
  #error ReleaseDir must be supplied
#endif

[Setup]
AppId={{145D9012-A4E4-4F2F-9D32-AF5EB578356D}
AppName=Finora
AppVersion={#ReleaseVersion}
AppPublisher=Finora
DefaultDirName={localappdata}\Programs\Finora
UsePreviousAppDir=no
DefaultGroupName=Finora
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir={#ReleaseDir}
OutputBaseFilename=Finora-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\finora.exe
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
RestartApplications=no
WizardStyle=modern
VersionInfoProductName=Finora
VersionInfoCompany=Finora
VersionInfoVersion={#ReleaseVersion}

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Finora"; Filename: "{app}\finora.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Finora"; Filename: "{app}\finora.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[InstallDelete]
Type: files; Name: "{autoprograms}\GlassLedger.lnk"
Type: files; Name: "{autodesktop}\GlassLedger.lnk"

[Run]
Filename: "{app}\finora.exe"; Description: "Open Finora"; Flags: nowait postinstall skipifsilent

[Code]
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  PreviousLocation, LegacyDirectory, LegacyUninstaller: String;
  ExitCode: Integer;
begin
  Result := '';
  LegacyDirectory := ExpandConstant('{localappdata}\Programs\GlassLedger');
  LegacyUninstaller := AddBackslash(LegacyDirectory) + 'unins000.exe';
  if not FileExists(LegacyUninstaller) then
    Exit;
  if not RegQueryStringValue(HKCU,
    'Software\Microsoft\Windows\CurrentVersion\Uninstall\{145D9012-A4E4-4F2F-9D32-AF5EB578356D}_is1',
    'InstallLocation', PreviousLocation) then
    Exit;
  if CompareText(AddBackslash(PreviousLocation), AddBackslash(LegacyDirectory)) <> 0 then
    Exit;
  if not Exec(LegacyUninstaller, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART',
    LegacyDirectory, SW_HIDE, ewWaitUntilTerminated, ExitCode) or (ExitCode <> 0) then
    Result := 'Close the previous version of Finora and run setup again.';
end;
