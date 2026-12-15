$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Invoke-Aws {
    & aws @args
    if ($LASTEXITCODE -ne 0) { throw 'AWS CLI command failed' }
}
$account = Invoke-Aws sts get-caller-identity --query Account --output text
if ($account -ne '868859238853') { throw 'Wrong AWS account. Select devproacademy.' }
$instance = terraform output -raw instance_id
if ($LASTEXITCODE -ne 0) { throw 'Terraform outputs unavailable' }
$buckets = terraform output -json buckets | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $buckets.releases) { throw 'Release bucket unavailable' }
$site = Join-Path $PSScriptRoot '..\site'
if (-not (Test-Path (Join-Path $site 'index.html'))) { throw 'Missing site/index.html' }
$zip = Join-Path $env:TEMP ('smartcart-' + [guid]::NewGuid() + '.zip')
$key = 'releases/' + [guid]::NewGuid() + '.zip'
$params = Join-Path $env:TEMP ('smartcart-ssm-' + [guid]::NewGuid() + '.json')
try {
    Compress-Archive -Path "$site\*" -DestinationPath $zip
    Invoke-Aws s3 cp $zip "s3://$($buckets.releases)/$key" --region ap-south-1
    $commands = @(
        '$ErrorActionPreference = "Stop"',
        'if (!(Test-Path C:\SmartCart\bootstrap.ready)) { throw "Bootstrap not ready" }',
        'Import-Module AWS.Tools.S3',
        "Read-S3Object -BucketName '$($buckets.releases)' -Key '$key' -File 'C:\SmartCart\release.zip' -Region ap-south-1",
        'Expand-Archive -Path C:\SmartCart\release.zip -DestinationPath C:\inetpub\wwwroot -Force',
        'if (!(Test-Path C:\inetpub\wwwroot\index.html)) { throw "Missing index.html" }'
    )
    $json = @{ commands = $commands } | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($params, $json, (New-Object System.Text.UTF8Encoding($false)))
    $id = Invoke-Aws ssm send-command --instance-ids $instance --document-name AWS-RunPowerShellScript --parameters "file://$params" --region ap-south-1 --query Command.CommandId --output text
    Invoke-Aws ssm wait command-executed --command-id $id --instance-id $instance --region ap-south-1
    Invoke-Aws ssm get-command-invocation --command-id $id --instance-id $instance --region ap-south-1 --output json
    terraform output -raw website_url
} finally {
    Remove-Item $zip,$params -ErrorAction SilentlyContinue
}
