@echo off
rem Clean-installs the VexelRay stack in dependency order, then tests every application and builds its
rem release native image. Run from anywhere; the sibling checkouts must sit beside this folder.
rem Logs land in logs\. Stops at the first library that fails; an application that fails is reported and skipped.
rem After vexelray-codec comes its decoder worker's native image, vexelray-decoder.exe, installed to Maven as the
rem vexelray-codec-worker exe that an application's native build copies beside itself (Rasterware). The codec's own
rem clean install builds only the worker's jar, so without this step an application would ship an older build's worker.
rem decoder-worker.ps1 checks that it does not (local-apps.ps1 and preflight.ps1 run it).
rem Arguments, if any, are the applications to build instead of all of them, by checkout name (local-apps.ps1 passes
rem them): build.cmd mainframe Pix. The libraries are built either way.
setlocal
set "APPS=mainframe text-editor-vexel-demo Pix vexplore calculator-vexel-demo vexelray-maistro vexelray-sim-physics-demo vexelray-inspector vexelray-scheduler"
if not "%~1"=="" set "APPS=%*"
set "ROOT=%~dp0.."
set "LOGS=%~dp0logs"
if not exist "%LOGS%" mkdir "%LOGS%"
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
where cl >nul 2>&1 || ( echo vcvars64 did not set up MSVC; run this from PowerShell or a developer prompt, not Git Bash & exit /b 1 )
rem vexplore's RemotesTest runs Git's sftp-server.exe, which needs msys-2.0.dll from Git's usr\bin. Appended, not
rem prepended: usr\bin has its own link.exe, and native-image must find MSVC's first.
set "PATH=%PATH%;C:\Program Files\Git\usr\bin"

for %%r in (vexelray-build intrabuf vexelray-fields atchung supirvast dxgi-bridge kronometer tactroller vexelray imagelib-wrapper vexelray-gui vexelray-framework ffmpeg-wrapper vexelray-codec vex-suite-common cott-engine cardinal concordance-indexer vexelray-sim-physics vexelray-installer) do (
  echo [%%r] clean install
  pushd "%ROOT%\%%r"
  call mvn -B clean install > "%LOGS%\%%r.log" 2>&1
  if errorlevel 1 ( echo [%%r] FAILED, see logs\%%r.log & popd & goto :failed )
  if "%%r"=="vexelray-codec" (
    echo [vexelray-decoder] native image
    call mvn -B -Pnative install -DskipTests -pl vexelray-codec-worker > "%LOGS%\vexelray-decoder.log" 2>&1
    if errorlevel 1 ( echo [vexelray-decoder] FAILED, see logs\vexelray-decoder.log & popd & goto :failed )
  )
  popd
)
rem Of pontif-framework, only what the text editor needs: pontif-tooling and pontif-compiler, and what they need from
rem the same checkout. The rest of it needs private artifacts no checkout here builds. build.sh does the same (MODULES).
echo [pontif-framework] clean install
pushd "%ROOT%\pontif-framework"
call mvn -B clean install -pl pontif-tooling,pontif-compiler -am > "%LOGS%\pontif-framework.log" 2>&1
if errorlevel 1 ( echo [pontif-framework] FAILED, see logs\pontif-framework.log & popd & goto :failed )
popd

set FAILED=
rem An application named by a folder of vexelray-sim-physics (its coupled demo, Physics Sim) is built there;
rem vexelray-sim-physics' own clean install above has built and tested what they depend on.
for %%r in (%APPS%) do (
  if exist "%ROOT%\vexelray-sim-physics\%%r\pom.xml" ( pushd "%ROOT%\vexelray-sim-physics\%%r" ) else ( pushd "%ROOT%\%%r" )
  echo [%%r] tests
  call mvn -B clean install > "%LOGS%\app-%%r.log" 2>&1
  if errorlevel 1 ( echo [%%r] FAILED, see logs\app-%%r.log & set FAILED=1 ) else (
    echo [%%r] native image
    call mvn -B -Pnative-release clean package -DskipTests > "%LOGS%\native-%%r.log" 2>&1
    if errorlevel 1 ( echo [%%r] NATIVE FAILED, see logs\native-%%r.log & set FAILED=1 )
  )
  popd
)
if defined FAILED ( echo Some applications failed. & goto :failed )
echo Build done.
exit /b 0

rem An exit /b inside a block that has more commands after it (the loop's popd) loses its code when this runs
rem under cmd /c without call: cmd /c then returns 0. So every failure exits from here, outside any block.
:failed
exit /b 1
