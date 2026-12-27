# Lists every package folder in the pub cache that has no pubspec.yaml, with its file count and change time: what a
# Remove-Item over a Flutter tree leaves behind. windows-round.sh runs it after every round.
$roots = @('@HOME@\AppData\Local\Pub\Cache\hosted\pub.dev', '@HOME@\AppData\Local\Pub\Cache\git')
$total = 0; $bad = @()
foreach ($r in $roots) {
  if (-not (Test-Path $r)) { continue }
  foreach ($d in Get-ChildItem $r -Directory -Force) {
    if ($d.Name -eq 'cache' -or $d.Name -eq '.cache') { continue }
    $total++
    if (-not (Test-Path (Join-Path $d.FullName 'pubspec.yaml'))) {
      $n = (Get-ChildItem $d.FullName -Force -Recurse -ErrorAction SilentlyContinue | Measure-Object).Count
      $bad += ('{0} files={1} changed={2:yyyy-MM-dd HH:mm}' -f $d.FullName, $n, $d.LastWriteTime)
    }
  }
}
"scanned $total, without pubspec.yaml: $($bad.Count)"
$bad
