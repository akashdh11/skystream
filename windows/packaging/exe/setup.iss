; The release channel (phase-1 overview §3.1). ISCC /DChannel=preview builds
; the preview installer: its own AppId, folder, names and file name, so it
; installs beside the production app instead of over it. Without /DChannel the
; installer is production's.
#ifndef Channel
  #define Channel "production"
#endif
#if Channel == "preview"
  #define AppId "{{0976E0AE-4D15-4271-9FDF-AEE32DB0F11C}"
  #define AppName "SkyStream Preview"
  #define SetupPrefix "SkyStream-Preview"
#else
  #define AppId "{{DA3F45DE-00B2-4EFC-81B0-BA101DCA73E8}"
  #define AppName "SkyStream"
  #define SetupPrefix "SkyStream"
#endif
; Never the app's bare name: so Windows calls the rules that it writes itself.
#define RemoteRule AppName + " phone remote"

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
; Inno 6's default text; Inno 7's drops "version" from the Add/Remove Programs name.
AppVerName={#AppName} version {#AppVersion}
AppPublisher=SkyStream
AppPublisherURL=https://github.com/skystream
AppSupportURL=https://github.com/skystream
AppUpdatesURL=https://github.com/skystream
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputBaseFilename={#SetupPrefix}-Windows-{#AppArch}-Setup-{#AppVersion}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
; Setup's icon, which the uninstaller gets too, and the app's one in Windows' list of apps.
SetupIconFile=..\..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\skystream.exe
; Installed files keep their real time; local times from a CI build in UTC put them hours ahead west of UTC.
TimeStampsInUTC=yes
#if AppArch == "x64"
  ArchitecturesAllowed=x64compatible
  ArchitecturesInstallIn64BitMode=x64compatible
#else
  ArchitecturesAllowed={#AppArch}
  ArchitecturesInstallIn64BitMode={#AppArch}
#endif

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
; Without the rule Windows asks when the remote is first switched on, and "Cancel"
; there shuts phones out for good. An update keeps what was chosen before.
Name: "phoneremote"; Description: "Let phones on your home network control {#AppName} (Windows Firewall)"; GroupDescription: "Phone remote:"

; Versions 2.8 and 2.9 brought another engine, and an update takes away nothing by
; itself: hundreds of its files would stay beside the new app. Only what those
; versions put there goes, and only where they are installed. Their plugin goes
; last, and only once the rest is gone: an update that was broken off, or that
; met a file some program still held, takes the rest away the next time.
[InstallDelete]
Type: files; Name: "{app}\libvlc.dll"; Check: HasOldPlayer
Type: files; Name: "{app}\libvlccore.dll"; Check: HasOldPlayer
Type: files; Name: "{app}\axvlc.dll"; Check: HasOldPlayer
Type: files; Name: "{app}\npvlc.dll"; Check: HasOldPlayer
Type: files; Name: "{app}\vlc-cache-gen.exe"; Check: HasOldPlayer
Type: filesandordirs; Name: "{app}\hrtfs"; Check: HasOldPlayer
Type: filesandordirs; Name: "{app}\locale"; Check: HasOldPlayer
Type: filesandordirs; Name: "{app}\lua"; Check: HasOldPlayer
Type: filesandordirs; Name: "{app}\plugins"; Check: HasOldPlayer
Type: filesandordirs; Name: "{app}\skins"; Check: HasOldPlayer
Type: files; Name: "{app}\vlc_player_plugin.dll"; Check: IsRestOfOldPlayerGone

[Files]
Source: "{#AppDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\skystream.exe"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\skystream.exe"; Tasks: desktopicon

; The rule goes first in any case, so there is never a second one, and none once
; the task is unticked. If netsh fails, Setup goes on.
[Run]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""{#RemoteRule}"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""{#RemoteRule}"" dir=in action=allow program=""{app}\skystream.exe"" protocol=TCP profile=private remoteip=localsubnet"; Flags: runhidden; Tasks: phoneremote
Filename: "{app}\skystream.exe"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""{#RemoteRule}"""; Flags: runhidden; RunOnceId: "PhoneRemoteRule"

[Code]
{ Whether version 2.8 or 2.9 is in the folder: no other app has this file. }
function HasOldPlayer: Boolean;
begin
  Result := FileExists(ExpandConstant('{app}\vlc_player_plugin.dll'));
end;

function IsGone(Name: String): Boolean;
begin
  Name := ExpandConstant('{app}\') + Name;
  Result := not FileExists(Name) and not DirExists(Name);
end;

{ Whether nothing else of it is left. Setup asks for each line of InstallDelete
  when its turn comes, so by then the lines before it have been carried out. }
function IsRestOfOldPlayerGone: Boolean;
begin
  Result := IsGone('libvlc.dll') and IsGone('libvlccore.dll') and
    IsGone('axvlc.dll') and IsGone('npvlc.dll') and
    IsGone('vlc-cache-gen.exe') and IsGone('hrtfs') and IsGone('locale') and
    IsGone('lua') and IsGone('plugins') and IsGone('skins');
end;
