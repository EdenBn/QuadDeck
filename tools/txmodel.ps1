# QuadDeck · © 2026 Eden Banim
# New-TXModel: copy an EdgeTX model to a new model named "QuadDeck" whose first screen is the QuadDeck widget
# (full screen, no top bar / trims / sliders) and the QuadDeck model image. The source model is only read. Every other screen moves one place
# along (EdgeTX keeps up to 10). Lines are kept byte for byte (EdgeTX mixes CRLF and LF); written as UTF-8 without BOM.
# EdgeTX 2.12 added the "App mode" layout: one zone, and a long touch opens the widget full screen without a menu
function AppMode([string]$Text) {
  $m = [regex]::Match($Text, '^semver: (\d+)\.(\d+)')
  return $m.Success -and ([int]$m.Groups[1].Value * 100 + [int]$m.Groups[2].Value) -ge 212
}
function New-TXModel([string]$Sd, [string]$SourceFile) {
  $models = Join-Path $Sd "MODELS"
  foreach ($m in Get-ChildItem $models -Filter "model*.yml") {
    if ((Get-Content $m.FullName -TotalCount 4) -match '^\s+name: "QuadDeck"') {
      $t = [IO.File]::ReadAllText($m.FullName)                     # existing model: only make sure it has the image
      $t2 = ([regex]::new('^(\s+bitmap: )".*?"', 'Multiline')).Replace($t, '$1"quaddeck.png"', 1)
      if (AppMode $t2) {                                            # 2.12+: our screen becomes App mode (hold = full screen)
        $t2 = ([regex]::new('LayoutId: Layout1x1(
?
\s+layoutData: 
?
\s+zones: 
?
\s+0:
?
\s+widgetName: QuadDeck)')).Replace($t2, 'LayoutId: Layout1x1AM$1')
      }
      if ($t2 -ne $t) { [IO.File]::WriteAllText($m.FullName, $t2, (New-Object Text.UTF8Encoding($false))) }
      return "exists:" + $m.Name
    }
  }
  $raw = [IO.File]::ReadAllText((Join-Path $models $SourceFile))
  $lines = [Collections.Generic.List[string]]($raw -split "`n")
  if (-not ($lines[0] -match '^semver:')) { throw "$SourceFile does not look like an EdgeTX model file" }

  # header name
  $h = $lines.FindIndex({ param($l) $l -match '^header:' })
  $n = $lines.FindIndex($h, { param($l) $l -match '^\s+name: ' })
  if ($h -lt 0 -or $n -lt 0 -or $n -gt $h + 4) { throw "no model name in $SourceFile" }
  $eol = if ($lines[$n].EndsWith("`r")) { "`r" } else { "" }
  $lines[$n] = '   name: "QuadDeck"' + $eol
  $b = $lines.FindIndex($h, { param($l) $l -match '^\s+bitmap: ' })
  if ($b -gt $h -and $b -le $h + 4) { $e2 = if ($lines[$b].EndsWith("`r")) { "`r" } else { "" }; $lines[$b] = '   bitmap: "quaddeck.png"' + $e2 }

  # screens: renumber, drop past 10, insert ours as screen 0
  $s = $lines.FindIndex({ param($l) $l -match '^screenData:' })
  $screen = @(
    '   0:', ('      LayoutId: ' + $(if (AppMode $raw) { 'Layout1x1AM' } else { 'Layout1x1' })), '      layoutData: ', '         zones: ', '            0:',
    '               widgetName: QuadDeck', '               widgetData: ', '                  options: ')
  foreach ($k in 0..4) {                 # Demo off, Summary on, TimerTip off, SagComp off, ArmedPic off
    $screen += @("                     ${k}:", '                        type: Bool', '                        value: ',
      ('                           boolValue: ' + ($(if ($k -eq 1) { 1 } else { 0 }))))
  }
  $screen += @('                     5:', '                        type: Signed', '                        value: ',   # DemoCraft 1 (a VALUE option)
    '                           signedValue: 1')
  $screen += '         options: '
  foreach ($k in 0..4) {                 # layout: no top bar, flight mode, sliders, trims, mirror
    $screen += @("            ${k}:", '               type: Bool', '               value: ', '                  boolValue: 0')
  }
  if ($s -lt 0) {                          # model without screens: add the block before topbarData (or at the end)
    $t = $lines.FindIndex({ param($l) $l -match '^topbarData:' }); if ($t -lt 0) { $t = $lines.Count - 1 }
    $lines.InsertRange($t, [string[]](@('screenData: ') + $screen))
  } else {
    $e = $s + 1
    while ($e -lt $lines.Count -and $lines[$e] -match '^\s') { $e++ }
    $keep = [Collections.Generic.List[string]]::new(); $drop = $false
    for ($i = $s + 1; $i -lt $e; $i++) {
      $l = $lines[$i]
      if ($l -match '^   (\d+):(\r?)$') {
        $idx = [int]$Matches[1] + 1
        $drop = $idx -ge 10
        $l = "   ${idx}:" + $Matches[2]
      }
      if (-not $drop) { $keep.Add($l) }
    }
    $lines.RemoveRange($s + 1, $e - $s - 1)
    $lines.InsertRange($s + 1, [string[]]($screen + $keep))
  }

  # next free modelN.yml
  $k = 1; while (Test-Path (Join-Path $models "model$k.yml")) { $k++ }
  $out = "model$k.yml"
  [IO.File]::WriteAllText((Join-Path $models $out), ($lines -join "`n"), (New-Object Text.UTF8Encoding($false)))
  return "created:" + $out
}
