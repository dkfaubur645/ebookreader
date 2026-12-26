param(
    [string]$Task = 'assembleHap',
    [string]$BuildMode = 'release',
    [switch]$Clean,
    [string]$LogFile = ''
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

$cli = Join-Path $root '.toolchain\command-line-tools'
$node = Join-Path $cli 'tool\node\node.exe'
$sdk = Join-Path $cli 'sdk'
$userHome = Join-Path $root '.toolchain\hvigor-user-home'
$env:DEVECO_SDK_HOME = $sdk
$env:HVIGOR_USER_HOME = $userHome
$env:NPM_CONFIG_CACHE = Join-Path $root '.toolchain\npm-cache'
$env:npm_config_cache = $env:NPM_CONFIG_CACHE
$env:NPM_CONFIG_PREFIX = Join-Path $root '.toolchain\npm-global'
# A JBR is not bundled with Command Line Tools. Use the locally installed
# OpenJDK 11 already present on this machine for any Java-based hvigor task.
$javaHome = 'D:\Mathematica\SystemFiles\Java\Windows-x86-64'
if (Test-Path -LiteralPath (Join-Path $javaHome 'bin\java.exe')) {
    $env:JAVA_HOME = $javaHome
    $env:PATH = (Join-Path $javaHome 'bin') + ';' + $env:PATH
}

$hvigorEntry = Get-ChildItem -Path (Join-Path $userHome 'project_caches\*\workspace\node_modules\@ohos\hvigor\bin\hvigor.js') -File -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $hvigorEntry) {
    Write-Output 'Hvigor workspace entry not found. Run the bundled hvigorw.bat once to populate the workspace.'
    exit 2
}
$env:NODE_PATH = Join-Path $hvigorEntry.Directory.Parent.Parent.Parent 'node_modules'
$argsList = @($hvigorEntry.FullName, $Task, '--mode', 'module', '-p', 'product=default', '-p', 'module=entry@default', '-p', ("buildMode=" + $BuildMode), '--no-daemon')
if ($Clean) { $argsList += '--no-incremental' }

Write-Output ("HVIGOR_COMMAND: `"$node`" `"$($hvigorEntry.FullName)`" " + ($argsList | Select-Object -Skip 1) -join ' ')
if ($LogFile.Length -gt 0) {
    & $node @argsList 2>&1 | Tee-Object -FilePath $LogFile
    $exit = $LASTEXITCODE
} else {
    & $node @argsList 2>&1
    $exit = $LASTEXITCODE
}
Write-Output ("HVIGOR_EXIT=" + $exit)
exit $exit
