---
name: git-checkpoints
description: >-
  Create clean, verified Git checkpoints after completing a milestone in this
  Roblox repository so gameplay-breaking changes can be reverted safely. Use
  when finishing a verified feature, refactor, or setup milestone.
---

# Git Checkpoints

In agentic game development, code can compile and pass static analysis while still breaking gameplay feel or mechanics. Use verified Git checkpoints to keep rollback cheap.

## Procedure

1. **Verify the workspace before committing:**
   ```powershell
   .\scripts\check.ps1
   .\scripts\test.ps1
   .\scripts\build.ps1
   ```
   Do not checkpoint a broken build or failing test unless the user explicitly asks for a WIP commit.

2. **Inspect pending changes:**
   ```powershell
   git status --short
   git diff --stat
   ```
   Confirm no secrets (`.env`, API keys) or generated artifacts (`build/`, `*.rbxl`, `sourcemap.json`, `.luau-types/`) are staged.

3. **Create a focused, atomic commit:**
   ```powershell
   git add <paths>
   git commit -m "<type>: <concise summary of verified milestone>"
   ```
   Prefer conventional prefixes (`feat:`, `fix:`, `refactor:`, `test:`, `chore:`) and describe what was verified (e.g. `feat: add round timer logic with Lune tests`).

4. **Confirm clean working tree:**
   ```powershell
   git status --short
   ```
