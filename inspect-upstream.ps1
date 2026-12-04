$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'inspect-upstream.log'
try {
    Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/shlima/keneetic-antifilter/master/routes/all-ipv4-aa.bat' -OutFile (Join-Path $PSScriptRoot 'upstream.bat')
    $lines = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'upstream.bat')
    "TOTAL=$($lines.Count)" | Out-File -FilePath $out -Encoding utf8
    for ($i = 780; $i -le [Math]::Min(830, $lines.Count); $i++) {
        "${i}: $($lines[$i-1])" | Out-File -FilePath $out -Encoding utf8 -Append
    }
    "--- tail ---" | Out-File -FilePath $out -Encoding utf8 -Append
    for ($i = [Math]::Max(1, $lines.Count - 20); $i -le $lines.Count; $i++) {
        "${i}: $($lines[$i-1])" | Out-File -FilePath $out -Encoding utf8 -Append
    }
} catch {
    "ERROR: $($_.Exception.Message)" | Out-File -FilePath $out -Encoding utf8
}
