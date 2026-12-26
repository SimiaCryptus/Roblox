[CmdletBinding()]
param(
	[switch]$Fix,
	[switch]$DownloadTypes
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot
try {
	$rokitBin = Join-Path $env:USERPROFILE ".rokit\bin"
	if ((Test-Path $rokitBin) -and ($env:Path -notlike "*$rokitBin*")) {
		$env:Path = "$rokitBin;$env:Path"
	}

	if ($Fix) {
		Write-Host "==> Formatting with StyLua..."
		stylua src tests
	} else {
		Write-Host "==> Checking formatting with StyLua..."
		stylua --check src tests
	}
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	Write-Host "==> Running Selene static analysis..."
	selene src
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	Write-Host "==> Generating Rojo sourcemap..."
	rojo sourcemap default.project.json --output sourcemap.json
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	$typesDir = Join-Path $RepoRoot ".luau-types"
	$typesFile = Join-Path $typesDir "globalTypes.d.luau"
	if ($DownloadTypes -and -not (Test-Path $typesFile)) {
		New-Item -ItemType Directory -Path $typesDir -Force | Out-Null
		Write-Host "==> Downloading Roblox globalTypes.d.luau..."
		Invoke-WebRequest -Uri "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile $typesFile
	}

	if (Test-Path $typesFile) {
		Write-Host "==> Running luau-lsp type analysis..."
		luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions=$typesFile src
		if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
	} else {
		Write-Host "==> Skipping luau-lsp analyze (.luau-types/globalTypes.d.luau not found; pass -DownloadTypes to fetch it)."
	}

	Write-Host "All checks passed."
}
finally {
	Pop-Location
}
