$ErrorActionPreference = 'Stop'
$server = Join-Path $PSScriptRoot 'serve.mjs'
$node = Get-Command node.exe -ErrorAction SilentlyContinue
if ($node) {
    & $node.Source $server
    exit $LASTEXITCODE
}

$code = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\Code.exe'
if (!(Test-Path -LiteralPath $code)) {
    throw 'Install Node.js 24 or later, then run node .\serve.mjs.'
}

$env:ELECTRON_RUN_AS_NODE = '1'
& $code $server | Write-Output
exit $LASTEXITCODE
