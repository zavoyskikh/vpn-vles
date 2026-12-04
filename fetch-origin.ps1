$out = Join-Path $PSScriptRoot 'fetch-origin.log'
git -C $PSScriptRoot fetch origin --prune 2>&1 | Out-File -FilePath $out -Encoding utf8
git -C $PSScriptRoot --no-pager log --oneline -3 origin/main 2>&1 | Out-File -FilePath $out -Encoding utf8 -Append
"--- diff HEAD origin/main ---" | Out-File -FilePath $out -Encoding utf8 -Append
git -C $PSScriptRoot --no-pager diff --stat HEAD origin/main 2>&1 | Out-File -FilePath $out -Encoding utf8 -Append
git -C $PSScriptRoot --no-pager log --oneline HEAD..origin/main 2>&1 | Out-File -FilePath $out -Encoding utf8 -Append
