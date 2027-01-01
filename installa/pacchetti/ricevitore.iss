; Installer del ricevitore, per il mini PC collegato alla TV. Solo per l'utente, senza password.
#ifndef Versione
  #define Versione "0.0.0"
#endif
[Setup]
AppId={{E3A1B0C4-1C6F-4B6E-8B52-6D0E4E6F2A77}
AppName=SuperExp Console
AppVersion={#Versione}
AppPublisher=SuperExp
DefaultDirName={localappdata}\Programs\SuperExp Console
PrivilegesRequired=lowest
DisableDirPage=yes
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
RestartApplications=no
UninstallDisplayIcon={app}\superexp-ricevitore.exe
SetupIconFile=..\..\trasmettitore\SuperExp.App\superexp.ico
OutputDir=..\..\uscita
OutputBaseFilename=superexp-ricevitore-windows-x64
WizardStyle=modern
[Languages]
Name: it; MessagesFile: "compiler:Languages\Italian.isl"
[Files]
Source: "..\..\ricevitore\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
Source: "..\windows.ps1"; DestDir: "{app}"; DestName: "installa.ps1"; Flags: ignoreversion
Source: "..\moonlight.ps1"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autoprograms}\SuperExp Console"; Filename: "{app}\superexp-ricevitore.exe"
[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\moonlight.ps1"""; StatusMsg: "Scarico e installo Moonlight, che serve per lo streaming..."; Flags: runhidden; Check: MancaMoonlight
[Code]
var
  PrimaVolta: Boolean;

function InitializeSetup: Boolean;
begin
  PrimaVolta := not FileExists(ExpandConstant('{localappdata}\Programs\SuperExp Console\superexp-ricevitore.exe'));
  Result := True;
end;

{ Solo alla prima installazione: un aggiornamento fatto dalla TV non deve fermarsi sulla richiesta di permesso di Windows. }
function MancaMoonlight: Boolean;
begin
  Result := PrimaVolta and not FileExists(ExpandConstant('{commonpf64}\Moonlight Game Streaming\Moonlight.exe'));
end;
