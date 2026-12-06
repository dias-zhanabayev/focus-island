# CLAUDE.md

## Project

Focus Island — native macOS notch companion for Claude Code: one task in focus, its sessions, a pomodoro timer, a task board. Monitors local sessions, surfaces permission and question events, and jumps back to the right terminal or Claude.app session. Local-first, no server.

Forked from Open Island (GPL-3.0, keep `LICENSE`). Swift targets keep their `OpenIsland*` names: the hooks binary path is written into `~/.claude/settings.json`, so renaming them needs a migration.

## Architecture

One Swift package (`OpenIsland`), four targets:

- **OpenIslandApp** — SwiftUI + AppKit shell. `AppModel` owns state.
- **OpenIslandCore** — Models, bridge transport (Unix socket, NDJSON), hook installers, session discovery & registry.
- **OpenIslandHooks** — CLI invoked by agent hooks. Forwards stdin payload → bridge.
- **OpenIslandSetup** — Installer CLI for agent config files.

Data flow: `agent hook → OpenIslandHooks (stdin) → Unix socket → BridgeServer → AppModel → UI`. On launch: registry restore → JSONL transcript discovery → reconcile with active processes → live bridge.

Requires macOS 14+, Swift 6.2.

## Build & run

```bash
swift build
swift test
swift run OpenIslandApp                            # canonical dev runtime
swift build -c release --product OpenIslandHooks
```

For Xcode: open `Package.swift`.

## Dev app (Focus Island.app)

`~/Applications/Focus Island.app` is a wrapper around the repo build; releases install to `/Applications/Focus Island.app`.

- **Launch**: `zsh scripts/launch-dev-app.sh` — never just `open -na`, the bundle goes stale.
- **One-time signing**: `zsh scripts/setup-dev-signing.sh` — without this every rebuild changes cdhash and silently invalidates TCC grants (Accessibility, Automation). Required for any AX-touching feature (precision jump, keystroke/menu injection).
- `scripts/harness.sh smoke` / `scripts/smoke-dev-app.sh` are for deterministic harness runs only.

## Workflow

- **Never edit in the main worktree.** Use `EnterWorktree` (preferred) or `git worktree add`, branched off latest local `main`.
- Branch name matches topic: `feat/<topic>`, `fix/<topic>`. One coherent change per round.
- Repo: public `dias-zhanabayev/focus-island` (`origin`). Open Island upstream remote and tags were removed; never add them back or push there. `main` on `origin` is the release branch.
- Conventional commit messages (`feat:`, `fix:`, `refactor:`, `docs:`, `chore:`). Never `--amend` unless asked.
- After changes: run the matching verification (`swift build` / `swift test` / manual). If no check exists, say so in the summary and still commit.
- Never `git reset --hard`, force-push, or overwrite user changes without explicit approval. If unexpected state appears, inspect — don't bulldoze.

## Scope guardrails

Current support matrix (agents / terminals / IDEs) lives in `README.md` — that's the single source of truth, keep it accurate at release time.

The project is past MVP and welcomes new ideas and creative directions, but the following stay off-limits without an explicit ask:

- Analytics or telemetry SDKs (Mixpanel etc.)
- Window-manager dependencies (`yabai` etc.)
- Claude-only assumptions that weaken the multi-agent model
- Anything that breaks local-first (remote-server dependencies, cloud-only paths)

## Release

- Local, from a clean `main` equal to `origin/main`: `zsh scripts/release.sh X.Y.Z`. It runs tests, builds a universal DMG/ZIP signed with the local "Open Island Dev Local" identity (`scripts/setup-dev-signing.sh`), tags `vX.Y.Z`, pushes the tag and creates the GitHub Release with the DMG, ZIP and Sparkle `appcast.xml`. No notarization.
- In-app updates: Sparkle reads `releases/latest/download/appcast.xml` daily and installs the ZIP after the user confirms. The appcast is signed with the EdDSA key in the release machine's login keychain (`zsh scripts/sparkle-tools.sh` prints the tools dir; `generate_keys -x <file>` exports a backup). Losing that key breaks updates for every installed copy. The public key lives in `scripts/package-app.sh`. The app links Sparkle with `disable-library-validation` because the local signing identity has no Team ID.
- Notes live in `docs/releases/vX.Y.Z.md` (Russian); the first line `# Focus Island vX.Y.Z — Title` becomes the release title. Before writing them, review `git log` since the last tag.
- Install/update for users: download `Focus.Island.dmg` from Releases and drag it to Applications (steps in `README.md`).
- CI (`.github/workflows/ci.yml`) is manual-only (`workflow_dispatch`) to save private-repo macOS minutes; run `zsh scripts/harness.sh ci` locally.

## Conventions

- `SessionState.apply(_:)` is the single source of truth for session mutations.
- Bridge protocol: newline-delimited JSON envelopes (`BridgeCodec`).
- All models `Sendable` + `Codable`.
- Hooks **fail open** — if app/bridge is down, the agent runs unchanged.
- Native macOS APIs over cross-platform abstractions. Small end-to-end slices over speculative scaffolding.

## Key files

- `Sources/OpenIslandApp/AppModel.swift` — central state, session management, bridge lifecycle
- `Sources/OpenIslandCore/SessionState.swift` — pure reducer
- `Sources/OpenIslandCore/AgentEvent.swift` — event enum driving all transitions
- `Sources/OpenIslandCore/BridgeTransport.swift` + `BridgeServer.swift` — socket protocol & dispatch
- `Sources/OpenIslandCore/ClaudeHooks.swift` — Claude Code hook payload models
- `Sources/OpenIslandApp/Focus/FocusCoordinator.swift`, `Sources/FocusCore/` — Focus Island logic
- `Sources/OpenIslandHooks/main.swift` — hook CLI entry
