$out = Join-Path $PSScriptRoot 'github-api.log'
$headers = @{ 'User-Agent' = 'cline-agent' }
try {
    "--- tree routes ---" | Out-File -FilePath $out -Encoding utf8
    $tree = Invoke-RestMethod -Headers $headers -Uri 'https://api.github.com/repos/shlima/keneetic-antifilter/git/trees/master?recursive=1'
    $tree.tree | Where-Object { $_.path -like 'routes/*' } | ForEach-Object { "$($_.path) $($_.size)" } | Out-File -FilePath $out -Encoding utf8 -Append
    "--- commits for all-ipv4-aa.bat ---" | Out-File -FilePath $out -Encoding utf8 -Append
    $commits = Invoke-RestMethod -Headers $headers -Uri 'https://api.github.com/repos/shlima/keneetic-antifilter/commits?path=routes/all-ipv4-aa.bat&per_page=10'
    $commits | ForEach-Object { "$($_.sha) $($_.commit.author.date) $($_.commit.message)" } | Out-File -FilePath $out -Encoding utf8 -Append
} catch {
    "ERROR: $($_.Exception.Message)" | Out-File -FilePath $out -Encoding utf8 -Append
}
