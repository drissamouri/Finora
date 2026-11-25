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
AppName=GlassLedger
AppVersion={#ReleaseVersion}
AppPublisher=GlassLedger
DefaultDirName={localappdata}\Programs\GlassLedger
DefaultGroupName=GlassLedger
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir={#ReleaseDir}
OutputBaseFilename=GlassLedger-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\glassledger.exe
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
RestartApplications=no
WizardStyle=modern
VersionInfoProductName=GlassLedger
VersionInfoCompany=GlassLedger
VersionInfoVersion={#ReleaseVersion}

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\GlassLedger"; Filename: "{app}\glassledger.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\GlassLedger"; Filename: "{app}\glassledger.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\glassledger.exe"; Description: "Open GlassLedger"; Flags: nowait postinstall skipifsilent
