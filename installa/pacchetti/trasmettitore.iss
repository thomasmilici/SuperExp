; Installer del trasmettitore, per il PC da gioco. Si installa solo per l'utente: il permesso di amministratore
; lo chiede poi il programma, quando prepara Apollo e il firewall.
#ifndef Versione
  #define Versione "0.0.0"
#endif
[Setup]
AppId={{B5D0F0A6-6C0B-4C7B-9C5B-2C1B7F5D7E11}
AppName=SuperExp
AppVersion={#Versione}
AppPublisher=SuperExp
DefaultDirName={localappdata}\Programs\SuperExp
PrivilegesRequired=lowest
DisableDirPage=yes
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
RestartApplications=no
UninstallDisplayIcon={app}\SuperExp.exe
SetupIconFile=..\..\trasmettitore\SuperExp.App\superexp.ico
OutputDir=..\..\uscita
OutputBaseFilename=superexp-trasmettitore-windows-x64
WizardStyle=modern
[Languages]
Name: it; MessagesFile: "compiler:Languages\Italian.isl"
[Files]
Source: "..\..\trasmettitore\pubblicato\SuperExp.exe"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autoprograms}\SuperExp"; Filename: "{app}\SuperExp.exe"
[Run]
Filename: "{app}\SuperExp.exe"; Flags: nowait postinstall; Description: "Apri SuperExp"
[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM SuperExp.exe"; Flags: runhidden; RunOnceId: "chiudi"
[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "SuperExp"; Flags: uninsdeletevalue
