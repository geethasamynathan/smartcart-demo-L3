$ErrorActionPreference='Stop'
foreach($f in @('index.html','app.js','style.css','catalog.js','telemetry.js','version.json')){if(!(Test-Path "site/$f")){throw "Missing $f"}}
Get-Content site/version.json -Raw | ConvertFrom-Json | Out-Null
