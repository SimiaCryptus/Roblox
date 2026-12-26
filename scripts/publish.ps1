[CmdletBinding()]
param(
	[ValidateSet("Saved", "Published")]
	[string]$VersionType = "Saved",
	[switch]$ConfirmPublish
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $ConfirmPublish) {
	Write-Error "Publishing requires explicit approval. Re-run with -ConfirmPublish after verifying build and tests."
	exit 1
}

$apiKey = $env:ROBLOX_OPEN_CLOUD_API_KEY
$universeId = $env:ROBLOX_UNIVERSE_ID
$placeId = $env:ROBLOX_PLACE_ID

if (-not $apiKey -or -not $universeId -or -not $placeId) {
	Write-Error "Missing required environment variables: ROBLOX_OPEN_CLOUD_API_KEY, ROBLOX_UNIVERSE_ID, ROBLOX_PLACE_ID."
	exit 1
}

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot
try {
	$placeFile = Join-Path $RepoRoot "build\game.rbxl"
	& (Join-Path $PSScriptRoot "build.ps1") -OutputPath $placeFile
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

	$uri = "https://apis.roblox.com/universes/v1/$universeId/places/$placeId/versions?versionType=$VersionType"
	Write-Host "==> Uploading $placeFile to Universe $universeId / Place $placeId ($VersionType)..."

	$headers = @{
		"x-api-key"    = $apiKey
		"Content-Type" = "application/octet-stream"
	}

	$response = Invoke-RestMethod -Method Post -Uri $uri -Headers $headers -InFile $placeFile
	Write-Host "Publish succeeded. Version number: $($response.versionNumber)"
}
finally {
	Pop-Location
}
