$out = Join-Path $PSScriptRoot 'git-full.log'
git -C $PSScriptRoot --no-pager log --all --date=iso --pretty=fuller 2>&1 |
    Out-File -FilePath $out -Encoding utf8
"--- reflog ---" | Out-File -FilePath $out -Encoding utf8 -Append
git -C $PSScriptRoot --no-pager reflog --date=iso 2>&1 |
    Out-File -FilePath $out -Encoding utf8 -Append
