# tools/validate.ps1 — static rule checker for the interactive math hub.
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools/validate.ps1                 # static checks (all chapters)
#   powershell -ExecutionPolicy Bypass -File tools/validate.ps1 -Only s2-ch04   # one chapter (prefix match)
#   ... -Browser    also loads each page in headless Edge and reports runtime script errors
#   ... -CheckGgb   also verifies every GeoGebra material ID against api.geogebra.org (needs internet)
#   ... -StrictGgb  with -CheckGgb: fail on visibility!=O, type=book, or G_count!=1
param([string]$Only = '', [switch]$Browser, [switch]$CheckGgb, [switch]$StrictGgb)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$tplPath = Join-Path $root 'chapters\_template\index.html'
$hub = [IO.File]::ReadAllText((Join-Path $root 'index.html'))
$tpl = [IO.File]::ReadAllText($tplPath)

function Get-Block([string]$text, [string]$marker, [string]$endTag) {
  $i = $text.IndexOf($marker)
  if ($i -lt 0) { return $null }
  $j = $text.IndexOf($endTag, $i)
  if ($j -lt 0) { return $null }
  return $text.Substring($i, $j - $i)
}
$tplCss = Get-Block $tpl 'SHARED DESIGN SYSTEM v1' '</style>'
$tplJs  = Get-Block $tpl 'SHARED TOOLKIT "MX" v1' '</script>'

$allPass = $true
$ggbAll = @{}
$dirs = Get-ChildItem (Join-Path $root 'chapters') -Directory | Where-Object { $_.Name -like "$Only*" -or ($Only -eq '' ) }

foreach ($d in $dirs) {
  $f = Join-Path $d.FullName 'index.html'
  $errs = New-Object System.Collections.Generic.List[string]
  $warn = New-Object System.Collections.Generic.List[string]
  if (-not (Test-Path $f)) { Write-Output "FAIL  $($d.Name): index.html missing"; $allPass = $false; continue }
  $t = [IO.File]::ReadAllText($f)
  $isTpl = $d.Name -eq '_template'

  # 1. Zero LaTeX: no dollar sign anywhere
  $n = ([regex]::Matches($t, '\$')).Count
  if ($n -gt 0) {
    $ln = 0; $hits = @()
    foreach ($line in ($t -split "`n")) { $ln++; if ($line.Contains('$')) { $hits += $ln } }
    $errs.Add("contains $n dollar sign(s) at line(s) " + (($hits | Select-Object -First 10) -join ', '))
  }
  # 2. Zero CDN / external resources
  foreach ($pat in @('(?i)katex', '(?i)mathjax', '(?i)<script[^>]+\bsrc\s*=', '(?i)<link[^>]+href\s*=\s*"https?:', '(?i)cdn\.|jsdelivr|unpkg|cdnjs|googleapis|fonts\.g', '(?i)<img[^>]+src\s*=\s*"https?:', '(?i)@import')) {
    if ($t -match $pat) { $errs.Add("external/LaTeX resource matched /$pat/: " + $matches[0]) }
  }
  # 3. No template literals
  if ($t.Contains('`')) { $errs.Add('contains backtick (template literals are not allowed)') }
  # 4. Shared blocks identical
  if (-not $isTpl) {
    if ((Get-Block $t 'SHARED DESIGN SYSTEM v1' '</style>') -ne $tplCss) { $errs.Add('shared <style> design-system block differs from template') }
    if ((Get-Block $t 'SHARED TOOLKIT "MX" v1' '</script>') -ne $tplJs) { $errs.Add('shared MX toolkit <script> block differs from template') }
  }
  # 5. data-chapter matches folder
  if ($t -match 'data-chapter="([^"]+)"') { if ($matches[1] -ne $d.Name) { $errs.Add("data-chapter='$($matches[1])' does not match folder") } } else { $errs.Add('missing data-chapter on <body>') }
  # 6. Manifest + anchors
  if (-not $isTpl) {
    $esc = [regex]::Escape($d.Name)
    $m = [regex]::Match($hub, "slug:\s*'$esc'[\s\S]*?sections:\s*\[([\s\S]*?)\]\s*\}")
    if (-not $m.Success) { $errs.Add('chapter not listed in hub CHAPTERS manifest') }
    else {
      foreach ($s in [regex]::Matches($m.Groups[1].Value, "'(\d+)\.(\d+)\s")) {
        $id = 's' + $s.Groups[1].Value + '-' + $s.Groups[2].Value
        if ($t -notmatch "<section[^>]+id=""$id""") { $errs.Add("missing <section id=""$id"">") }
      }
    }
  }
  # 7. Quiz containers vs MX.quiz calls
  $boxes = [regex]::Matches($t, '<div[^>]*\sdata-quiz="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
  $calls = [regex]::Matches($t, "MX\.quiz\(\s*'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
  foreach ($b in $boxes) { if ($calls -notcontains $b) { $errs.Add("quiz container '$b' has no MX.quiz call") } }
  foreach ($c in $calls) { if ($boxes -notcontains $c) { $errs.Add("MX.quiz('$c') has no container") } }
  # 8. Duplicate ids
  $ids = [regex]::Matches($t, '\sid="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
  $dups = $ids | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }
  if ($dups) { $errs.Add('duplicate ids: ' + ($dups -join ', ')) }
  # 9. Content stats
  $nEx = ([regex]::Matches($t, 'class="explore"')).Count
  $ggb = @([regex]::Matches($t, 'class="ggb-card"[^>]*data-ggb="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'MATERIAL_ID' })
  foreach ($g in $ggb) { if (-not $ggbAll.ContainsKey($g)) { $ggbAll[$g] = @() }; $ggbAll[$g] += $d.Name }
  $nQ = ([regex]::Matches($t, 'question_html\s*:')).Count
  if (-not $isTpl -and $nEx -lt 3) { $warn.Add("only $nEx explorations") }

  $stat = "explore=$nEx ggb=$($ggb.Count) quizItems=$nQ quizSets=$($calls.Count) size=$([math]::Round($t.Length/1KB))KB"
  if ($errs.Count) { $allPass = $false; Write-Output "FAIL  $($d.Name)  [$stat]"; $errs | ForEach-Object { Write-Output "      - $_" } }
  else { Write-Output "PASS  $($d.Name)  [$stat]" }
  $warn | ForEach-Object { Write-Output "      ~ warning: $_" }
}

# Hub: every ready chapter has a folder
if ($Only -eq '') {
  foreach ($m in [regex]::Matches($hub, "slug:\s*'([^']+)'[^\n]*status:\s*'ready'")) {
    $slug = $m.Groups[1].Value
    if (-not (Test-Path (Join-Path $root "chapters\$slug\index.html"))) { $allPass = $false; Write-Output "FAIL  hub: '$slug' is marked ready but chapters/$slug/index.html is missing" }
  }
  if ($hub.Contains('$')) { $allPass = $false; Write-Output 'FAIL  hub index.html contains a dollar sign' }
}

if ($Browser) {
  Write-Output '--- headless browser check ---'
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  $targets = @($dirs | ForEach-Object { Join-Path $_.FullName 'index.html' })
  if ($Only -eq '') { $targets += (Join-Path $root 'index.html') }
  foreach ($f in $targets) {
    $prof = Join-Path $env:TEMP ('mxedge' + (Get-Random))
    $out = Join-Path $env:TEMP ('mxdom' + (Get-Random) + '.html')
    $uri = ([Uri]$f).AbsoluteUri
    $p = Start-Process -FilePath $edge -ArgumentList @('--headless', '--disable-gpu', '--no-first-run', '--disable-extensions', "--user-data-dir=`"$prof`"", '--virtual-time-budget=5000', '--dump-dom', $uri) -RedirectStandardOutput $out -RedirectStandardError "$out.err" -PassThru -Wait -NoNewWindow
    $dom = [IO.File]::ReadAllText($out)
    $name = Split-Path (Split-Path $f -Parent) -Leaf
    if ($f -eq (Join-Path $root 'index.html')) {
      $cards = ([regex]::Matches($dom, 'class="card')).Count
      if ($cards -gt 0) { Write-Output "OK    hub  (cards rendered: $cards)" } else { $allPass = $false; Write-Output 'FAIL  hub  (no cards rendered)' }
    } else {
      $ready = $dom -match 'data-mx-ready="1"'
      $err = ''
      if ($dom -match '<div id="mx-errors"[^>]*>([^<]*)<') { $err = $matches[1] }
      $qi = ([regex]::Matches($dom, 'class="q-item')).Count
      $svgEmpty = ([regex]::Matches($dom, '<svg[^>]*>\s*</svg>')).Count
      if ($ready -and -not $err) { Write-Output "OK    $name  (rendered quiz items: $qi, empty svgs: $svgEmpty)" }
      else { $allPass = $false; Write-Output "FAIL  $name  ready=$ready error=[$err]" }
    }
    Remove-Item $out, "$out.err" -ErrorAction SilentlyContinue
    Remove-Item $prof -Recurse -Force -ErrorAction SilentlyContinue
  }
}

if ($CheckGgb) {
  Write-Output '--- GeoGebra material check ---'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  foreach ($g in ($ggbAll.Keys | Sort-Object)) {
    try {
      $r = Invoke-WebRequest -UseBasicParsing -Uri "https://api.geogebra.org/v1.0/materials/$g" -TimeoutSec 20
      $j = $r.Content | ConvertFrom-Json
      if ($j.deleted) { $allPass = $false; Write-Output "DEAD  $g (deleted)  in $($ggbAll[$g] -join ',')" }
      elseif ($StrictGgb) {
        $gCnt = (@($j.elements | Where-Object { $_.type -eq 'G' })).Count
        if ($j.visibility -ne 'O') { $allPass = $false; Write-Output "FAIL  $g (vis=$($j.visibility), type=$($j.type))  in $($ggbAll[$g] -join ',')" }
        elseif ($j.type -eq 'book') { $allPass = $false; Write-Output "FAIL  $g (unembeddable type=book)  in $($ggbAll[$g] -join ',')" }
        elseif ($gCnt -ne 1) { $allPass = $false; Write-Output "FAIL  $g (G_count=$gCnt != 1)  in $($ggbAll[$g] -join ',')" }
        else { Write-Output "OK    $g  '$($j.title)'  [$($ggbAll[$g] -join ',')]" }
      }
      else { Write-Output "OK    $g  '$($j.title)'  [$($ggbAll[$g] -join ',')]" }
    } catch { $allPass = $false; Write-Output "DEAD  $g  ($($_.Exception.Message))  in $($ggbAll[$g] -join ',')" }
  }
}

if ($allPass) { Write-Output 'ALL PASS' } else { Write-Output 'SOME CHECKS FAILED' }
