param([string]$Bucket,[string]$Release,[string]$ExpectedHash)
$ErrorActionPreference='Stop'
if($Release -notmatch '^[a-f0-9]{40}$' -or $ExpectedHash -notmatch '^[a-f0-9]{64}$'){throw 'Invalid release inputs'}
if(!(Test-Path C:\SmartCart\bootstrap.ready)){throw 'Bootstrap incomplete'}
Import-Module AWS.Tools.S3
Import-Module WebAdministration
$zip="C:\SmartCart\$Release.zip"; $dest="C:\SmartCart\releases\$Release"
Read-S3Object -BucketName $Bucket -Key "releases/$Release.zip" -File $zip | Out-Null
if((Get-FileHash $zip -Algorithm SHA256).Hash -ne $ExpectedHash){throw 'Checksum mismatch'}
New-Item -ItemType Directory -Force $dest | Out-Null
Expand-Archive $zip $dest -Force
$old=(Get-ItemProperty 'IIS:\Sites\Default Web Site' -Name physicalPath).Value
try {
 Set-ItemProperty 'IIS:\Sites\Default Web Site' -Name physicalPath -Value $dest
 foreach($path in @('/','/app.js','/style.css','/catalog.js','/telemetry.js','/version.json')){if((Invoke-WebRequest "http://localhost$path" -UseBasicParsing).StatusCode -ne 200){throw "Smoke test failed: $path"}}
 $v=Invoke-RestMethod http://localhost/version.json
 Write-Output "Verified release $Release version $($v.version)"
} catch {Set-ItemProperty 'IIS:\Sites\Default Web Site' -Name physicalPath -Value $old;throw}
