<powershell>
$ErrorActionPreference='Stop'
Start-Transcript C:\smartcart-bootstrap.log -Append
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
New-Item -ItemType Directory -Force C:\SmartCart | Out-Null
Install-WindowsFeature Web-Server,Web-Static-Content,Web-Default-Doc,Web-Http-Logging -IncludeManagementTools
Import-Module WebAdministration
if ((Get-WebSite -Name 'Default Web Site').State -ne 'Started') { Start-WebSite 'Default Web Site' }
Set-Content -Path C:\inetpub\wwwroot\index.html -Value '<html><body><h1>SmartCart infrastructure ready</h1><p>Deploy the application release next.</p></body></html>' -Encoding UTF8
$version='${exporter_version}'
$url="https://github.com/prometheus-community/windows_exporter/releases/download/v$version/windows_exporter-$version-amd64.msi"
Invoke-WebRequest -UseBasicParsing $url -OutFile C:\SmartCart\exporter.msi
$p=Start-Process msiexec.exe -ArgumentList '/i C:\SmartCart\exporter.msi /qn /norestart ENABLED_COLLECTORS=cpu,memory,logical_disk,os,system,net,iis LISTEN_PORT=9182' -Wait -PassThru
if($p.ExitCode -notin @(0,3010)){throw 'Exporter install failed'}
Install-PackageProvider NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null
Install-Module AWS.Tools.S3 -Scope AllUsers -Force -AllowClobber -Repository PSGallery
Set-Service AmazonSSMAgent -StartupType Automatic
Start-Service AmazonSSMAgent
New-Item -ItemType File -Force C:\SmartCart\bootstrap.ready | Out-Null
Stop-Transcript
</powershell>