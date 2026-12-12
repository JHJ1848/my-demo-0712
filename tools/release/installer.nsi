Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor zlib
!include "MUI2.nsh"
!include "x64.nsh"
!define PRODUCT "开拓者小镇"
!define DISPLAY "开拓者小镇 0.1.0（未上线）"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\PlanarBuilder"
!define APPDIR "$LOCALAPPDATA\Programs\PlanarBuilder"
!define LINK "$SMPROGRAMS\开拓者小镇.lnk"

Name "${DISPLAY}"
OutFile "${SETUP}"
InstallDir "${APPDIR}"
BrandingText "开拓者小镇 · 0.1.0 · 未上线"
VIProductVersion "0.1.0.0"
VIAddVersionKey /LANG=2052 "ProductName" "${PRODUCT}"
VIAddVersionKey /LANG=2052 "ProductVersion" "0.1.0"
VIAddVersionKey /LANG=2052 "FileDescription" "${DISPLAY} Windows x64 离线安装程序"
VIAddVersionKey /LANG=2052 "FileVersion" "0.1.0.0"
VIAddVersionKey /LANG=2052 "LegalCopyright" "开拓者小镇"

!define MUI_WELCOMEPAGE_TITLE "安装${DISPLAY}"
!define MUI_WELCOMEPAGE_TEXT "此版本仅供内部体验。$\r$\n$\r$\n安装范围为当前 Windows 用户，无需管理员权限。安装完成后，可从开始菜单打开游戏。$\r$\n$\r$\n安装目录$\r$\n$INSTDIR$\r$\n$\r$\n更新前请先退出游戏。卸载将保留玩家存档。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TEXT "已安装${DISPLAY}。$\r$\n$\r$\n请在开始菜单中打开「开拓者小镇」。如需卸载，请使用 Windows 设置中的「已安装的应用」。"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "此版本需要 64 位 Windows。" /SD IDOK
    Abort
  ${EndIf}
  SetRegView 64
  SetShellVarContext current
  StrCpy $INSTDIR "${APPDIR}"
  ReadRegStr $0 HKCU "${REGKEY}" "InstallLocation"
  StrCmp $0 "$INSTDIR" ready
  IfFileExists "$INSTDIR\*.*" conflict
  IfFileExists "${LINK}" conflict ready
  conflict:
    MessageBox MB_ICONSTOP "安装目录或开始菜单中已有同名内容，请先检查并保留原文件。" /SD IDOK
    Abort
  ready:
FunctionEnd

Section "Game"
  SetOutPath "$INSTDIR"
  File "${GAME}\PlanarBuilder.exe"
  File "${GAME}\PlanarBuilder.pck"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "${LINK}" "$INSTDIR\PlanarBuilder.exe"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "${DISPLAY}"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "0.1.0"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\PlanarBuilder.exe"
  WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  SetRegView 64
  ReadRegStr $0 HKCU "${REGKEY}" "InstallLocation"
  StrCmp $0 "${APPDIR}" +2
  Abort
  StrCpy $INSTDIR "${APPDIR}"
  ; Only remove files owned by setup. Never recurse into player data.
  Delete "$INSTDIR\PlanarBuilder.exe"
  Delete "$INSTDIR\PlanarBuilder.pck"
  IfFileExists "$INSTDIR\PlanarBuilder.exe" locked
  IfFileExists "$INSTDIR\PlanarBuilder.pck" locked
  Delete "${LINK}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${REGKEY}"
  Goto done
  locked:
    MessageBox MB_ICONSTOP "请先退出游戏，再重新卸载。" /SD IDOK
    Abort
  done:
SectionEnd
