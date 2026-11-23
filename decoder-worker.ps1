<#
.SYNOPSIS
  Dot-sourced by local-apps.ps1 and preflight.ps1: Test-DecoderWorker, which checks that no application is about to
  ship a decoder worker older than the codec it was built with.

.DESCRIPTION
  An application that plays video (Rasterware) ships vexelray-decoder.exe beside its own exe: the codec's decoder worker
  (vexelray-codec's docs/decoder-worker.md), copied by the application's native build from Maven, where it is the
  vexelray-codec-worker artifact's exe. The codec's own clean install builds only the worker's jar; its native image is
  a separate step (build.cmd runs it after vexelray-codec). A codec installed without that step leaves the old exe in
  ~/.m2, and the next application build would copy it beside an application built against the new jars, with nothing
  to say so. The worker and the application speak a protocol they were built with together.

  For every application whose windows binaries include a vexelray-decoder.exe:
    - the copy in its target\ must be byte for byte an exe in ~/.m2 (vexelray-codec-worker, any version), or it came
      from a worker build that has since been replaced: rebuild the application;
    - that exe must be no older than any vexelray-codec jar of the same version in ~/.m2, or the codec was installed
      again without its worker: run build.cmd, or the native step alone (DEPLOYING.md, The decoder worker).
#>

function Test-DecoderWorker {
    param([Parameter(Mandatory)][object[]]$Apps)   # each with .Repo (the folder of its installer.json) and .App (it, read)
    $m2 = Join-Path $HOME '.m2\repository\dev\vexelray\codec'
    $workerDir = Join-Path $m2 'vexelray-codec-worker'
    $problems = @()
    foreach ($a in $Apps) {
        foreach ($b in @($a.App.windows.binaries | Where-Object { (Split-Path $_.source -Leaf) -eq 'vexelray-decoder.exe' })) {
            $copy = Join-Path $a.Repo $b.source
            if (-not (Test-Path $copy)) { $problems += "$($a.App.name): no $copy"; continue }
            $hash = (Get-FileHash $copy -Algorithm SHA256).Hash
            $source = Get-ChildItem $workerDir -Recurse -Filter 'vexelray-codec-worker-*-windows-x86_64.exe' -ErrorAction SilentlyContinue |
                      Where-Object { (Get-FileHash $_.FullName -Algorithm SHA256).Hash -eq $hash } | Select-Object -First 1
            if (-not $source) {
                $problems += "$($a.App.name): its $($b.source) is no worker in ~/.m2 any more (the codec's worker was built again since); rebuild $($a.App.name)"
                continue
            }
            $version = $source.Directory.Name
            $newer = @(Get-ChildItem $m2 -Recurse -Filter "*-$version.jar" -ErrorAction SilentlyContinue |
                       Where-Object { $_.Directory.Name -eq $version -and $_.LastWriteTimeUtc -gt $source.LastWriteTimeUtc })
            if ($newer) {
                $names = ($newer | ForEach-Object { $_.Directory.Parent.Name } | Sort-Object -Unique) -join ', '
                $problems += "$($a.App.name): its decoder worker (built $($source.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))) is older than the codec installed since ($names): run build.cmd, which builds the worker after the codec"
            }
        }
    }
    return $problems
}
