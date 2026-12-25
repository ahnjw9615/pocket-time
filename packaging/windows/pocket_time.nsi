Unicode true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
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
!insertmacro MUI_LANGUAGE "Korean"

!macro checkRunning
  !ifndef TESTROOT
    System::Call 'kernel32::OpenMutexW(i 0x00100000, i 0, w "Local\dev.h0ng95.PocketTime") p.r0'
    ${If} $0 != 0
      System::Call 'kernel32::CloseHandle(p r0)'
      MessageBox MB_OK|MB_ICONEXCLAMATION "트레이에서 포켓타임을 완전히 종료한 후 다시 실행해 주세요." /SD IDOK
      SetErrorLevel 2
      Abort
    ${EndIf}
  !endif
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
    Abort "64비트 Windows가 필요합니다."
  ${EndIf}
  SetShellVarContext current
  StrCpy $INSTDIR "${ROOT}"
  !insertmacro checkRunning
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
    Abort "설치에 실패했습니다. 앱을 종료하고 디스크 공간을 확인해 주세요."
  conflict:
    Abort "기존 폴더에 포켓타임 설치본 이외의 파일이 있습니다."
  done:
SectionEnd

Section "Uninstall"
  IfFileExists "$INSTDIR\app\.pocket-time" +2
    Abort "포켓타임 설치 경로를 확인할 수 없습니다."
  SetOutPath "$INSTDIR"
  RMDir /r "$INSTDIR\app"
  IfFileExists "$INSTDIR\app\*.*" 0 +2
    Abort "실행 중인 앱을 종료해 주세요."
  Delete "${LINK}"
  DeleteRegKey HKCU "${KEY}"
  Delete "$INSTDIR\Uninstall.exe"
  SetOutPath "$TEMP"
  RMDir "$INSTDIR"
SectionEnd
