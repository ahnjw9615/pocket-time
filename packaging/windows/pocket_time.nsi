Unicode true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
Var Updating
!define MUI_ICON "..\..\windows\runner\resources\app_icon.ico"
!define MUI_UNICON "${MUI_ICON}"
!define NAME "Pocket Time"
!ifdef TESTROOT
  !define ROOT "${TESTROOT}\Pocket Time"
  !define LINK "${TESTROOT}\Pocket Time.lnk"
  !define KEY "Software\dev.h0ng95\PocketTimeInstallerTest\${TESTID}"
!else
  !define ROOT "$LOCALAPPDATA\Programs\Pocket Time"
  !define LINK "$SMPROGRAMS\Pocket Time.lnk"
  !define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.h0ng95.PocketTime"
!endif
Name "${NAME} ${VERSION}"
OutFile "${OUTPUT}"
InstallDir "${ROOT}"
BrandingText "Pocket Time"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NAME}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "Pocket Time Setup"
VIAddVersionKey "LegalCopyright" "dev.h0ng95"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\app\pocket_time.exe"
!define MUI_FINISHPAGE_RUN_NOTCHECKED
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Korean"
!insertmacro MUI_LANGUAGE "Japanese"

LangString QuitFirst ${LANG_ENGLISH} "Quit Pocket Time from the system tray, then try again."
LangString QuitFirst ${LANG_KOREAN} "트레이에서 포켓타임을 완전히 종료한 후 다시 실행해 주세요."
LangString QuitFirst ${LANG_JAPANESE} "タスクトレイからPocket Timeを終了して、もう一度お試しください。"
LangString NeedsX64 ${LANG_ENGLISH} "Pocket Time requires 64-bit Windows."
LangString NeedsX64 ${LANG_KOREAN} "64비트 Windows가 필요합니다."
LangString NeedsX64 ${LANG_JAPANESE} "64ビット版のWindowsが必要です。"
LangString InstallFailed ${LANG_ENGLISH} "Installation failed. Close Pocket Time and check available disk space."
LangString InstallFailed ${LANG_KOREAN} "설치에 실패했습니다. 앱을 종료하고 디스크 공간을 확인해 주세요."
LangString InstallFailed ${LANG_JAPANESE} "インストールできませんでした。アプリを終了し、ディスクの空き容量を確認してください。"
LangString Conflict ${LANG_ENGLISH} "The destination folder contains files outside this installation."
LangString Conflict ${LANG_KOREAN} "기존 폴더에 포켓타임 설치본 이외의 파일이 있습니다."
LangString Conflict ${LANG_JAPANESE} "インストール先にPocket Time以外のファイルがあります。"
LangString InvalidPath ${LANG_ENGLISH} "Could not verify the Pocket Time installation folder."
LangString InvalidPath ${LANG_KOREAN} "포켓타임 설치 경로를 확인할 수 없습니다."
LangString InvalidPath ${LANG_JAPANESE} "Pocket Timeのインストール先を確認できません。"

!macro checkRunning
  !ifndef TESTROOT
    System::Call 'kernel32::OpenMutexW(i 0x00100000, i 0, w "Local\dev.h0ng95.PocketTime") p.r0'
    ${If} $0 != 0
      System::Call 'kernel32::CloseHandle(p r0)'
      MessageBox MB_OK|MB_ICONEXCLAMATION "$(QuitFirst)" /SD IDOK
      SetErrorLevel 2
      Abort
    ${EndIf}
  !endif
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
    Abort "$(NeedsX64)"
  ${EndIf}
  SetShellVarContext current
  StrCpy $INSTDIR "${ROOT}"
  ${GetParameters} $0
  ${If} $0 == "/S /UPDATE"
    StrCpy $Updating 1
    !ifndef TESTROOT
      ; The caller exits only after starting this verified installer.
      ; Close each handle so we don't keep the single-instance mutex alive.
      StrCpy $1 120
      ${Do}
        System::Call 'kernel32::OpenMutexW(i 0x00100000, i 0, w "Local\dev.h0ng95.PocketTime") p.r0'
        ${If} $0 == 0
          ${ExitDo}
        ${EndIf}
        System::Call 'kernel32::CloseHandle(p r0)'
        Sleep 250
        IntOp $1 $1 - 1
      ${LoopWhile} $1 > 0
    !endif
  ${EndIf}
  !insertmacro checkRunning
FunctionEnd

Function LaunchUpdatedGame
  StrCmp $Updating 1 0 done
  IfFileExists "$INSTDIR\app\.pocket-time" 0 done
  SetOutPath "$INSTDIR\app"
  !ifdef TESTROOT
    FileOpen $0 "${TESTROOT}\restarted" w
    FileWrite $0 "${VERSION}"
    FileClose $0
  !else
    Exec '"$INSTDIR\app\pocket_time.exe"'
  !endif
  done:
FunctionEnd

Function .onInstSuccess
  Call LaunchUpdatedGame
FunctionEnd

Function .onInstFailed
  ; After rollback the marker once again belongs to the previous build.
  Call LaunchUpdatedGame
FunctionEnd

Function un.onInit
  SetShellVarContext current
  StrCmp $INSTDIR "${ROOT}" +2
    Abort
  !insertmacro checkRunning
FunctionEnd

Section
  ; Only replace a bundle previously created by this installer. Data lives
  ; in the separate Flutter application support directory.
  IfFileExists "$INSTDIR\staged\*.*" conflict
  IfFileExists "$INSTDIR\old\*.*" conflict
  IfFileExists "$INSTDIR\app\*.*" 0 stage
  IfFileExists "$INSTDIR\app\.pocket-time" stage conflict
  stage:
    SetOutPath "$INSTDIR\staged"
    SetOverwrite on
    ClearErrors
    File /r "${SOURCE}\*"
    File "${RUNTIME}\msvcp140.dll"
    File "${RUNTIME}\vcruntime140.dll"
    File "${RUNTIME}\vcruntime140_1.dll"
    FileOpen $0 "$INSTDIR\staged\.pocket-time" w
    FileWrite $0 "${VERSION}"
    FileClose $0
    SetOutPath "$INSTDIR"
    IfErrors fail
    WriteUninstaller "$INSTDIR\Uninstall.exe"
    IfErrors fail
    IfFileExists "$INSTDIR\app\.pocket-time" 0 activate
    Rename "$INSTDIR\app" "$INSTDIR\old"
    IfErrors fail
  activate:
    Rename "$INSTDIR\staged" "$INSTDIR\app"
    IfErrors rollback
    SetOutPath "$INSTDIR\app"
    CreateShortcut "${LINK}" "$INSTDIR\app\pocket_time.exe"
    WriteRegStr HKCU "${KEY}" "DisplayName" "${NAME}"
    WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
    WriteRegStr HKCU "${KEY}" "Publisher" "dev.h0ng95"
    WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\app\pocket_time.exe"
    WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
    WriteRegDWORD HKCU "${KEY}" "NoModify" 1
    WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
    IfFileExists "$INSTDIR\old\.pocket-time" 0 done
    RMDir /r "$INSTDIR\old"
    Goto done
  rollback:
    IfFileExists "$INSTDIR\old\.pocket-time" 0 fail
    Rename "$INSTDIR\old" "$INSTDIR\app"
  fail:
    RMDir /r "$INSTDIR\staged"
    Abort "$(InstallFailed)"
  conflict:
    Abort "$(Conflict)"
  done:
SectionEnd

Section "Uninstall"
  IfFileExists "$INSTDIR\app\.pocket-time" +2
    Abort "$(InvalidPath)"
  SetOutPath "$INSTDIR"
  RMDir /r "$INSTDIR\app"
  IfFileExists "$INSTDIR\app\*.*" 0 +2
    Abort "$(QuitFirst)"
  Delete "${LINK}"
  DeleteRegKey HKCU "${KEY}"
  Delete "$INSTDIR\Uninstall.exe"
  SetOutPath "$TEMP"
  RMDir "$INSTDIR"
SectionEnd
