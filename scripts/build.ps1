[CmdletBinding()]
param(
	[string]$OutputPath = "build/game.rbxl"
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

	$outDir = Split-Path -Path $OutputPath -Parent
	if ($outDir -and -not (Test-Path $outDir)) {
		New-Item -ItemType Directory -Path $outDir -Force | Out-Null
	}

	Write-Host "==> Generating Rojo sourcemap..."
	rojo sourcemap default.project.json --output sourcemap.json
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	Write-Host "==> Building Roblox place ($OutputPath)..."
	rojo build default.project.json --output $OutputPath
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	Write-Host "Build succeeded: $OutputPath"
}
finally {
	Pop-Location
}
