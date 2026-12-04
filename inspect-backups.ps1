$out = Join-Path $PSScriptRoot 'backups.log'
"--- git stash ---" | Out-File -FilePath $out -Encoding utf8
git -C $PSScriptRoot stash list 2>&1 | Out-File -FilePath $out -Encoding utf8 -Append
"--- backups ---" | Out-File -FilePath $out -Encoding utf8 -Append
$backupRoot = Join-Path $env:APPDATA 'Code\Backups'
if (Test-Path $backupRoot) {
    Get-ChildItem -LiteralPath $backupRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq 'entries.json' } |
        ForEach-Object {
            $json = Get-Content -LiteralPath $_.FullName -Raw -ErrorAction SilentlyContinue
            if ($json -match 'tunnel-ipv4') {
                "$($_.FullName)" | Out-File -FilePath $out -Encoding utf8 -Append
                $json | Out-File -FilePath $out -Encoding utf8 -Append
            }
        }
} else {
    "no backup root: $backupRoot" | Out-File -FilePath $out -Encoding utf8 -Append
}
"--- recent files in repo ---" | Out-File -FilePath $out -Encoding utf8 -Append
Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.LastWriteTime -gt (Get-Date).AddDays(-2) } |
    Sort-Object LastWriteTime -Descending |
    ForEach-Object { "$($_.LastWriteTime.ToString('s')) $($_.FullName)" } |
    Out-File -FilePath $out -Encoding utf8 -Append
