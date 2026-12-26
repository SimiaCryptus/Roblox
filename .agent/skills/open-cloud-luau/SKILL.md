---
name: open-cloud-luau
description: >-
  Configure and run headless Roblox engine tests via the Roblox Open Cloud Luau
  Execution API. Use when setting up automated Roblox server tests beyond local
  Lune unit tests, or integrating place CI/CD verification.
---

# Roblox Open Cloud Luau Execution

Use Open Cloud Luau Execution when tests need a real Roblox server engine (DataModel, `Workspace`, physics, Roblox services) rather than pure Luau under Lune.

## Key Constraints

- Execution limit: **5 minutes per task**, **10 concurrent tasks per place** (per Roblox Open Cloud documentation).
- Headless engine tests verify server logic, instance hierarchies, and Roblox API behavior, **not** client rendering or gameplay feel (still verify visually in Roblox Studio).
- Requires an explicit test Universe/Place and an Open Cloud API key scoped to Luau execution (and optionally place upload for test builds).

## Required Environment Variables

Never commit these to git; load from user environment variables or a gitignored `.env.local`:

- `ROBLOX_OPEN_CLOUD_API_KEY` — Open Cloud API key with `universe-place-luau-execution-session:write` (and `universe-place:write` only if uploading test places)
- `ROBLOX_UNIVERSE_ID` — target test Universe ID
- `ROBLOX_PLACE_ID` — target test Place ID

## Typical Integration Workflow

1. **Build and upload to a dedicated test place** (only with explicit user approval):
   ```powershell
   .\scripts\publish.ps1 -VersionType Saved -ConfirmPublish
   ```
2. **Create a Luau Execution task** via `POST https://apis.roblox.com/cloud/v2/universes/{universeId}/places/{placeId}/versions/{versionId}/luau-execution-session-tasks` with header `x-api-key: $env:ROBLOX_OPEN_CLOUD_API_KEY` and JSON body `{ "script": "<luau test runner>" }`.
3. **Poll the returned task path** until `state` reaches `COMPLETE` or `FAILED`.
4. **Fetch task logs** via the task's `/logs` endpoint and fail the local command if `state != "COMPLETE"` or assertions failed.

## References

- Roblox Open Cloud Luau Execution docs: https://create.roblox.com/docs/cloud/reference/features/luau-execution
- Official CI/CD demo repository: https://github.com/Roblox/place-ci-cd-demo
