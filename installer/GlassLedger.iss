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
DefaultDirName={localappdata}\Programs\GlassLedger
DefaultGroupName=Finora
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir={#ReleaseDir}
OutputBaseFilename=Finora-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\glassledger.exe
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
Name: "{autoprograms}\Finora"; Filename: "{app}\glassledger.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Finora"; Filename: "{app}\glassledger.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[InstallDelete]
Type: files; Name: "{autoprograms}\GlassLedger.lnk"
Type: files; Name: "{autodesktop}\GlassLedger.lnk"

[Run]
Filename: "{app}\glassledger.exe"; Description: "Open Finora"; Flags: nowait postinstall skipifsilent
