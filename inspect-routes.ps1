$out = Join-Path $PSScriptRoot 'routes-info.log'
$path = Join-Path $PSScriptRoot 'routes\tunnel-ipv4.txt'
$lines = Get-Content -LiteralPath $path
"TOTAL=$($lines.Count)" | Out-File -FilePath $out -Encoding utf8
for ($i = 775; $i -le $lines.Count; $i++) {
    "${i}: $($lines[$i-1])" | Out-File -FilePath $out -Encoding utf8 -Append
}
