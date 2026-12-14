param(
	[Parameter(Mandatory = $true)]
	[string]$Godot,
	[string]$OutputDir = "",
	[switch]$DebugBuild
)

$ErrorActionPreference = "Stop"
$godotPath = (Resolve-Path -LiteralPath $Godot).Path
$projectPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path

$versionOutput = (& $godotPath --headless --version 2>&1 | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $versionOutput -ne "4.7.2.stable.official.ed1daf0bf") {
	throw "Unexpected Godot version: $versionOutput"
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
	$OutputDir = Join-Path $projectPath "target\dist\SoloRxjh-godot-1-windows-x64"
}
if (Test-Path -LiteralPath $OutputDir) {
	throw "Output directory already exists (refusing to overwrite): $OutputDir"
}
New-Item -ItemType Directory -Path $OutputDir | Out-Null

$exePath = Join-Path $OutputDir "SoloRxjh.exe"
if ($DebugBuild) {
	$exportOutput = & $godotPath --headless --path $projectPath --export-debug "Windows Desktop" $exePath 2>&1 | Out-String
}
else {
	$exportOutput = & $godotPath --headless --path $projectPath --export-release "Windows Desktop" $exePath 2>&1 | Out-String
}
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exePath)) {
	throw "Godot export failed:`n$exportOutput"
}

$pckPath = Join-Path $OutputDir "SoloRxjh.pck"
if (-not (Test-Path -LiteralPath $pckPath)) {
	throw "Missing exported PCK file: $pckPath"
}

$licensesSrc = Join-Path $projectPath "LICENSES"
if (Test-Path -LiteralPath $licensesSrc) {
	Copy-Item -LiteralPath $licensesSrc -Destination (Join-Path $OutputDir "LICENSES") -Recurse
}
$readmeSrc = Join-Path $projectPath "README.md"
if (Test-Path -LiteralPath $readmeSrc) {
	Copy-Item -LiteralPath $readmeSrc -Destination (Join-Path $OutputDir "README.md")
}

$shaLines = @()
Get-ChildItem -LiteralPath $OutputDir -File -Recurse | Sort-Object FullName | ForEach-Object {
	$rel = $_.FullName.Substring($OutputDir.Length).TrimStart('\', '/').Replace('\', '/')
	$hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
	$shaLines += "$hash  $rel"
}
$shaPath = Join-Path $OutputDir "SHA256SUMS.txt"
Set-Content -LiteralPath $shaPath -Value $shaLines -Encoding UTF8

"Exported SoloRxjh release package to: $OutputDir ($($shaLines.Count) files)"
