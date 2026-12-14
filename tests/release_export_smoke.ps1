param(
	[Parameter(Mandatory = $true)]
	[string]$Godot
)

$ErrorActionPreference = "Stop"
$godotPath = (Resolve-Path -LiteralPath $Godot).Path
$projectPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$exportScript = Join-Path $projectPath "tools\export_release.ps1"

$tempRoot = Join-Path $env:TEMP ("SoloRxjh-release-smoke-" + [guid]::NewGuid().ToString("N"))
$distDir = Join-Path $tempRoot "dist"
$saveRoot = Join-Path $tempRoot "save_root"
$externalCwd = Join-Path $tempRoot "external_cwd"
New-Item -ItemType Directory -Path $saveRoot | Out-Null
New-Item -ItemType Directory -Path $externalCwd | Out-Null

try {
	$exportResult = & $exportScript -Godot $godotPath -OutputDir $distDir -DebugBuild 2>&1 | Out-String
	if ($LASTEXITCODE -ne 0) {
		throw "Release export script failed:`n$exportResult"
	}

	$exePath = Join-Path $distDir "SoloRxjh.exe"
	$pckPath = Join-Path $distDir "SoloRxjh.pck"
	$shaPath = Join-Path $distDir "SHA256SUMS.txt"
	if (-not (Test-Path -LiteralPath $exePath) -or -not (Test-Path -LiteralPath $pckPath) -or -not (Test-Path -LiteralPath $shaPath)) {
		throw "Exported package is missing required artifacts."
	}

	Push-Location -LiteralPath $externalCwd
	try {
		$runOut = & $exePath --headless --quit-after 2 -- --save-dir $saveRoot 2>&1 | Out-String
		if ($LASTEXITCODE -ne 0 -or $runOut -match '(?m)^ERROR:|SCRIPT ERROR:') {
			throw "Exported executable offline startup failed:`n$runOut"
		}
	}
	finally {
		Pop-Location
	}
	"PASS release_export_smoke.ps1"
}
finally {
	Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
