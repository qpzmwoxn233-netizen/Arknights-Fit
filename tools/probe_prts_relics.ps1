# 慢慢试探 PRTS 藏品页面（前台会被 WAF 限流，所以放到后台按节奏跑）
$UA = "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
$log = "D:\游戏\Arknights：无际纷争拟合\test\prts_probe.txt"
$titles = @("藏品一览", "岁的界园志异/藏品", "界园志异", "藏品", "岁的界园志异")
Start-Sleep -Seconds 120
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log -Encoding UTF8
foreach($t in $titles){
  $enc = [System.Uri]::EscapeDataString($t)
  $out = Join-Path $env:TEMP ("pp_" + [guid]::NewGuid().ToString('N').Substring(0,6) + ".html")
  $code = curl.exe -s -o $out -w "%{http_code}" --max-time 25 -H $UA -H "Accept: text/html" -H "Referer: https://prts.wiki/" "https://prts.wiki/w/$enc"
  "=== $t code=$code" | Add-Content $log -Encoding UTF8
  if($code -eq "200"){
    $c = Get-Content $out -Raw -Encoding UTF8
    $names = [regex]::Matches($c, "media\.prts\.wiki/(?:thumb/)?[0-9a-f]/[0-9a-f]{2}/([^/""'\s]+?\.png)") | ForEach-Object { [System.Uri]::UnescapeDataString($_.Groups[1].Value) } | Sort-Object -Unique
    $names | Select-Object -First 60 | ForEach-Object { "    $_" | Add-Content $log -Encoding UTF8 }
  }
  Start-Sleep -Seconds 25
}
"done $(Get-Date -Format HH:mm:ss)" | Add-Content $log -Encoding UTF8
