[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot
try {
	$rokitBin = Join-Path $env:USERPROFILE ".rokit\bin"
	if ((Test-Path $rokitBin) -and ($env:Path -notlike "*$rokitBin*")) {
		$env:Path = "$rokitBin;$env:Path"
	}

	Write-Host "==> Running Lune unit tests..."
	lune run tests/run.luau
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	Write-Host "All tests passed."
}
finally {
	Pop-Location
}
