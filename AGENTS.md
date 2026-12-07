# AGENTS.md

Instructions for AI coding agents working in the `upgradetree` repository.

## Repository & Routing Map

- `loader.lua` — Universal entrypoint loaded by users from `main`. Detects `game.PlaceId` / `game.GameId`, strips any leading UTF-8 BOM, compiles via `loadstring`, and runs the matching script:
  - **Vibez's Upgrade Tree** (`GameId = 10300413625`, `PlaceId = 119845742952964`) -> `vibez_upgrade_autobuyer.lua`
  - **The Uncanny Upgrade Tree** (`GameId = 10770737890`, `PlaceId = 77206854728295`) -> `upgrade_purchaser.lua`
- `vibez_upgrade_autobuyer.lua` — Modular Luau script with a WindUI dashboard organized into 12 numbered sections:
  1. Lifecycle & Clean Reload Guard (`getgenv().VibezUpgradeAutobuyer.destroy`)
  2. Services & `SafeUtils`
  3. Runtime State, Janitor & Default Config
  4. Stud Config Loader & Game State Reader (Live Data)
  5. Purchase Policy (Pure Evaluator)
  6. Upgrade Autobuyer Engine
  7. Reset Layer Controller (separate per-layer cooldowns, upgrade-wait gates, Smart Reset ROI, Event RLs)
  8. Misc Controller (AFK suite, movement, visuals, optimizer, blackhole atom collector)
  9. Config Manager (`VibezAutobuyerConfigs` JSON save/load/delete/autoload)
  10. Event Bindings & Background Loops
  11. WindUI Dashboard
  12. Destroy / Export API & Bootstrap
- `upgrade_purchaser.lua` — Modular WindUI upgrade purchaser for The Uncanny Upgrade Tree (`getgenv().UncannyUpgradePurchaser.destroy` and `__UncannyPurchaserWindow`; architecture: `SafeUtils` -> `TreeState` -> `PurchasePolicy` -> `UpgradePurchaser` -> `ConfigManager` -> `MiscController` -> WindUI Dashboard).
- `README.md` — Public documentation of loadstrings and user-facing features. Update it whenever user-visible features change.

## Mandatory Coding & Safety Standards

- **UTF-8 Without BOM Only:** Never save files with a UTF-8 BOM (`0xEF 0xBB 0xBF`), which breaks Luau `loadstring`. In PowerShell, never use `Set-Content -Encoding UTF8` (which writes a BOM); always use UTF-8 without BOM (e.g., `System.Text.UTF8Encoding($false)`).
- **Clean Reload Idempotency:** Re-running a script in the same Roblox session must invoke the prior `destroy()`, disconnect all `RBXScriptConnection`s, stop all background `task.spawn` loops, and destroy previous WindUI windows so loops and listeners never stack.
- **Defensive Executor & Remote Calls:** Guard executor globals (`getgenv`, `fireclickdetector`, `request`/`http_request`, `readfile`/`writefile`/`isfolder`/`makefolder`, `setfpscap`, `queue_on_teleport`), remote calls (`FireServer`, `InvokeServer` with timeouts), and `HttpService` JSON operations with `pcall` and type checks. Fail closed on load (`AutoBuyEnabled = false` unless explicitly restored by user autoload config).
- **Minimal, Scoped Diffs & Complete Code:** Modify only the lines required for the task. Preserve existing line endings (`core.autocrlf = false` is set in this repo; do not reformat whole files). Never leave `TODO`/`FIXME` placeholders or stubbed logic.
- **Strict Privacy:** This is a public repository. Never include personal Roblox usernames, `UserId`s, Discord webhook URLs, API tokens, or local machine paths/account names in any file.

## Live Runtime Verification (`madium` MCP)

Because `loader.lua` fetches live from `main`, verify script changes before pushing whenever a matching Roblox client is active:

1. Call `list_runtime_clients` to find the active client PID matching the target `PlaceId` / `GameId` (never assume an old PID is still alive across game restarts).
2. Test execution on the target client via `execute_luau` / `eval_luau`.
3. Check `tail_console` to confirm zero syntax/runtime errors and verify clean reload teardown.

## Pre-Push Checklist & Git Workflow

1. Confirm modified files have no UTF-8 BOM (`HasUTF8BOM = False`).
2. Confirm no leaked personal identifiers, tokens, or `TODO`/`FIXME` stubs exist.
3. Inspect `git diff` to ensure clean, scoped edits without unintended line-ending churn.
4. Commit and push to `origin main` (`git push origin main`).
