$ErrorActionPreference = 'Stop'
$taskZutioPhotos = (Get-Content supabase/data/zutio_recipes_20261207.json -Raw | ConvertFrom-Json).recipes
$taskZutioResults = @($taskZutioPhotos | ForEach-Object -Parallel {
    $taskZutioPhoto = $_
    try {
        $taskZutioResponse = Invoke-WebRequest -Method Head -Uri $taskZutioPhoto.image_url -TimeoutSec 25 -SkipHttpErrorCheck
        [pscustomobject]@{id=$taskZutioPhoto.id;status=[int]$taskZutioResponse.StatusCode;type=[string]$taskZutioResponse.Headers['Content-Type']}
    } catch { [pscustomobject]@{id=$taskZutioPhoto.id;status=0;type=$_.Exception.Message} }
} -ThrottleLimit 5)
$taskZutioBad = @($taskZutioResults | Where-Object { $_.status -ne 200 -or $_.type -notmatch 'image/webp' })
$taskZutioResults | ConvertTo-Json -Depth 5 | Set-Content build/zutio-live-image-check.json -Encoding utf8
if ($taskZutioBad.Count -gt 0) {
    $taskZutioBad | ConvertTo-Json -Depth 5
    throw "$($taskZutioBad.Count) Rezeptbilder nicht erreichbar"
}
Write-Output 'PASS: Alle 120 neuen Rezeptbilder antworten mit HTTP 200 und image/webp.'
