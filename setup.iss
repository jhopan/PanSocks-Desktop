; PanSocks Desktop - Inno Setup Script
; Build: Compile with Inno Setup Compiler (free)
; Download: https://jrsoftware.org/isdl.php

#define MyAppName "PanSocks"
#define MyAppVersion "1.7.0.14"
#define MyAppPublisher "JhopanStore"
#define MyAppExeName "PanSocks.exe"
#define MyAppURL "https://github.com/jhopan/PanSocks-Desktop"

[Setup]
AppId={{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\PanSocks
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
OutputDir=installer_output
OutputBaseFilename=PanSocks_Setup_v{#MyAppVersion}
VersionInfoVersion={#MyAppVersion}.0
SetupIconFile=app.ico
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#MyAppExeName}
UsePreviousAppDir=yes
; Jangan pakai folder Start Menu lama: setelah ganti nama, entri harus muncul
; sebagai "PanSocks", bukan "Socks Client Desktop".
UsePreviousGroup=no
; Task lama (autostart yang dulu tercentang) jangan diwarisi.
UsePreviousTasks=no
DisableDirPage=auto
CloseApplications=force
AppMutex=SocksClientDesktopMutex

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop icon"; GroupDescription: "Additional icons:"
; Autostart TIDAK dicentang default: app butuh admin, jadi kalau dicentang
; Windows menampilkan UAC setiap login.
Name: "autostart"; Description: "Start with &Windows"; GroupDescription: "Startup:"; Flags: unchecked

[Files]
Source: "PanSocks.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "embed/sing-box.exe"; DestDir: "{app}"; Flags: ignoreversion

; Sisa entri versi lama (namanya masih "Socks Client Desktop"): installer lama
; tidak di-uninstall otomatis karena AppId-nya sama, jadi shortcut lamanya
; dihapus di sini supaya Start Menu/pencarian tidak menampilkan dua nama.
[InstallDelete]
Type: filesandordirs; Name: "{commonprograms}\Socks Client Desktop"
Type: files; Name: "{autodesktop}\Socks Client Desktop.lnk"
Type: files; Name: "{commonstartup}\Socks Client Desktop.lnk"
; Binary dengan nama lama yang tertinggal di folder install (installer lama
; memakai {autopf}\SocksClientDesktop yang dipakai ulang oleh versi ini).
Type: files; Name: "{app}\SocksClient.exe"

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon
Name: "{commonstartup}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: autostart

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent

; Catatan: {localappdata}\SocksClientDesktop TIDAK dihapus (berisi settings.json
; pengguna; menghapusnya juga akan menghapus setelan saat upgrade).
[UninstallDelete]
Type: files; Name: "{app}\config.json"
Type: files; Name: "{app}\settings.json"
Type: files; Name: "{app}\sing-box.exe"
Type: files; Name: "{app}\sing-box.log"
Type: files; Name: "{app}\.lock"
