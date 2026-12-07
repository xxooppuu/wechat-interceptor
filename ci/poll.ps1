$ErrorActionPreference = 'Continue'
$repo = 'xxooppuu/wechat-interceptor'
$dest = 'C:\Users\Administrator\Documents\deepseek-harness\default-workspace\wechat-interceptor\artifacts'

$inp = "protocol=https`nhost=github.com`n`n"
$cred = ($inp | git credential fill 2>$null) -split "`r?`n"
$tok = ($cred | Where-Object { $_ -match '^password=' }) -replace '^password=', ''
$h = @{ Authorization = "token $tok"; Accept = "application/vnd.github+json"; 'User-Agent' = 'iriscode' }
$base = "https://api.github.com/repos/$repo"

$deadline = (Get-Date).AddMinutes(30)
$lastLine = ''
$run = $null

while ((Get-Date) -lt $deadline) {
    $runs = (Invoke-WebRequest "$base/actions/runs?per_page=3" -Headers $h -UseBasicParsing).Content | ConvertFrom-Json
    $run = $runs.workflow_runs | Where-Object { $_.name -eq 'build' } | Select-Object -First 1
    if (-not $run) { Start-Sleep -Seconds 15; continue }

    $jobs = (Invoke-WebRequest "$base/actions/runs/$($run.id)/jobs" -Headers $h -UseBasicParsing).Content | ConvertFrom-Json
    $line = ($jobs.jobs | ForEach-Object { "{0}={1}/{2}" -f $_.name, $_.status, $_.conclusion }) -join '  |  '
    if ($line -ne $lastLine) {
        "[{0:HH:mm:ss}] run {1} status={2}" -f (Get-Date), $run.id, $run.status
        "    $line"
        $lastLine = $line
    }
    if ($run.status -eq 'completed') { break }
    Start-Sleep -Seconds 20
}

"=== final ==="
"run {0} : {1} / {2}" -f $run.id, $run.status, $run.conclusion
$jobs = (Invoke-WebRequest "$base/actions/runs/$($run.id)/jobs" -Headers $h -UseBasicParsing).Content | ConvertFrom-Json
foreach ($j in $jobs.jobs) {
    "{0,-32} {1}" -f $j.name, $j.conclusion
    foreach ($s in $j.steps) { if ($s.conclusion -and $s.conclusion -ne 'success' -and $s.conclusion -ne 'skipped') { "      -> step [{0}] {1}" -f $s.number, $s.name } }
}

# any failed job: pull its log tail
foreach ($j in $jobs.jobs) {
    if ($j.conclusion -eq 'failure') {
        "--- log tail: $($j.name) ---"
        try {
            $resp = Invoke-WebRequest "$base/actions/jobs/$($j.id)/logs" -Headers $h -MaximumRedirection 5 -UseBasicParsing
            $text = if ($resp.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($resp.Content) } else { $resp.Content }
            [IO.File]::WriteAllText((Join-Path $env:TEMP ("job-{0}.log" -f $j.id)), $text)
            ($text -split "`n" | Select-Object -Last 40) -join "`n"
        } catch { "log fetch failed: $($_.Exception.Message)" }
    }
}

# artifacts
$arts = (Invoke-WebRequest "$base/actions/runs/$($run.id)/artifacts" -Headers $h -UseBasicParsing).Content | ConvertFrom-Json
if ($arts.artifacts.Count -gt 0) {
    if (-not (Test-Path $dest)) { New-Item -ItemType Directory -Path $dest -Force | Out-Null }
    foreach ($a in $arts.artifacts) {
        $zip = Join-Path $dest ("$($a.name).zip")
        try {
            Invoke-WebRequest "$base/actions/artifacts/$($a.id)/zip" -Headers $h -OutFile $zip -UseBasicParsing
            "{0,-32} {1,10:N1} KB  -> {2}" -f $a.name, ($a.size_in_bytes / 1KB), $zip
            $outDir = Join-Path $dest $a.name
            if (Test-Path $outDir) { Remove-Item $outDir -Recurse -Force }
            Expand-Archive -Path $zip -DestinationPath $outDir -Force
            Get-ChildItem -Recurse $outDir -File | ForEach-Object { "      $($_.Name)  $([math]::Round($_.Length/1KB,1)) KB" }
        } catch { "artifact $($a.name) download failed: $($_.Exception.Message)" }
    }
} else { "no artifacts" }
"done"
