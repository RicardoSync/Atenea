; Instalador de Atenea (Inno Setup 6).
; Lo normal es generarlo con: powershell -File installer\build.ps1
; (compila la app y le pasa la versión de pubspec.yaml).

#ifndef AppVersion
  #define AppVersion "0.0.1"
#endif
#define AppName "Atenea"
#define AppExe "atenea.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
; No cambiar AppId: así Windows reconoce las actualizaciones.
AppId={{6F1C2B7E-4A0D-4E59-9C3B-2B8E5A7D1A44}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Ricardo Escobedo
; Por usuario: no pide permisos de administrador. Además, si Atenea corriera
; como administrador ya no podría pegar en apps normales.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
SetupIconFile=..\windows\runner\resources\app_icon.ico
WizardStyle=modern
WizardImageFile=images\wizard-100.bmp,images\wizard-200.bmp
WizardSmallImageFile=images\wizard-small-100.bmp,images\wizard-small-200.bmp
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\build\installer
OutputBaseFilename=Atenea-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "autostart"; Description: "Iniciar Atenea al encender Windows (recomendado: el atajo solo funciona si está abierta)"
Name: "desktopicon"; Description: "Crear acceso directo en el escritorio"; Flags: unchecked

[Files]
; Todo el build de Flutter: exe, DLLs y la carpeta data\. Nunca un .env:
; la API key se guarda desde la app en %APPDATA%\com.escobedo\atenea\.env.
Source: "{#BuildDir}\*"; DestDir: "{app}"; Excludes: ".env,.env.*"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon
Name: "{userstartup}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: autostart

[Run]
Filename: "{app}\{#AppExe}"; Description: "Abrir Atenea ahora"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Atenea vive en la bandeja: hay que cerrarla para poder borrar sus archivos.
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im {#AppExe}"; Flags: runhidden; RunOnceId: "CerrarAtenea"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
// Al actualizar, cierra la instancia que está en la bandeja para poder
// reemplazar el exe (Atenea no tiene ventana visible que cerrar).
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/f /im {#AppExe}', '',
       SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(300);
  Result := '';
end;
