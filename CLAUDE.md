# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter app (iOS, Android, macOS, Windows, Linux) that turns a Home Assistant Lovelace dashboard into native remote controls: each dashboard **view** becomes one remote page, and each **button card**'s `tap_action` (e.g. `perform-action: remote.send_command` + `data.command`) is sent back to Home Assistant on press. Home Assistant stays the single source of truth for remote layout and commands; the app never edits dashboards.

Requirements, design decisions and the task list live in the OpenSpec change `openspec/changes/ha-dashboard-remote-control/`; `design.md` explains the non-obvious choices (D1–D10).

## Commands

```bash
flutter pub get
flutter analyze                       # lints: package:flutter_lints/flutter.yaml; platform folders excluded
flutter test                          # all tests
flutter test test/path/to_test.dart   # one file
flutter test --plain-name "name"      # one test by name
flutter run -d macos                  # or ios / android / windows / linux
```

`lib/ha` and `lib/dashboard` stay free of UI imports. Regenerate the icon map with `python3 tool/generate_mdi_icon_map.py` (MDI version must match the `flutter_mdi_icons` font).

App icons: `python3 tool/generate_app_icons.py` (needs `rsvg-convert`) writes `assets/icon/*` + the multi-size Windows `.ico`, then `dart run flutter_launcher_icons` writes Android/iOS/macOS; afterwards `git checkout ios/Runner.xcodeproj/project.pbxproj` (the generator corrupts `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS`). Linux installs `icon_rounded.png` as `data/app_icon.png` and sets it in `my_application.cc`.

## Planning workflow (OpenSpec)

Changes are spec-driven with the `openspec` CLI (`openspec/config.yaml`, schema `spec-driven`). Skills/commands in `.claude/`: `/opsx:propose`, `/opsx:update`, `/opsx:apply`, `/opsx:sync`, `/opsx:archive`, `/opsx:explore`.

- `openspec status --change <name>` / `openspec validate <name> --strict` before and after editing artifacts.
- Spec scenarios must use `#### Scenario:` (exactly 4 `#`) with **WHEN**/**THEN** bullets, or validation silently drops them.
- Project rules from `openspec/config.yaml`: proposals stay under 500 words and always have a "Non-goals" section; tasks are chunks of at most ~10 minutes of work.
- Implement by working through `tasks.md` checkboxes (`- [ ] X.Y`) via `/opsx:apply`, ticking them as done.
- Commits use Conventional Commits.

## Architecture

Layered modules under `lib/`; features only depend downward:

- `ui/` — **only** place allowed to touch `adaptive_platform_ui`, Material or Cupertino directly. Wrappers (`AppShell`, `AppScaffold`, `AppButton`, `AppTextField`, `AppAlert`, `AppNotification`, `AppMenu`, `AppPicker`, `AppProgress`) select style via `PlatformStyle`: Cupertino on iOS + macOS, Material 3 on Android/Windows/Linux. Reason: `adaptive_platform_ui` 1.0.2 decides per widget with `dart:io Platform.isIOS` and falls back to Material everywhere else, so macOS would render Material — the wrappers render Flutter Cupertino widgets on macOS instead. The package only ships native code for iOS/Android; watch for `MissingPluginException` on desktop. iOS minimum is 15.0.
- `core/` — `AppConfig`, server-address normalization (bare host → `http://host:8123`), `SecureConfigStore` over `flutter_secure_storage` (all config + tokens; never fall back to insecure storage; per-key reads/deletes only, because the legacy macOS keychain rejects `readAll`/`deleteAll` with errSecParam -50), `BonsoirHaDiscovery` (plugin adapters live here so `ha/` stays pure Dart), typed errors.
- `ha/` — `AuthClient` drives HA's login flow with user name/password (`/auth/login_flow` → `/auth/login_flow/{id}` → `/auth/token`, then `refresh_token` grants) because HA APIs accept only bearer tokens; `AuthSession` shares one in-flight refresh and re-logs in when the refresh token is revoked. `HaWebSocket` is one persistent authenticated socket (`/api/websocket`, id-correlated `Completer`s) used for `lovelace/dashboards/list`, `lovelace/config`, `get_states` and every button press (`call_service`). `discovery.dart`: `HaDiscovery` interface and pure mDNS TXT → `DiscoveredServer` mapping (`internal_url` → `base_url` → address:port).
- `dashboard/` — pure parser: Lovelace JSON → sealed `RemoteNode` tree (`RowNode`(centered)/`ColumnNode`/`GridNode`/`HeadingNode`/`SelectNode`/`ButtonNode` with `holdAction`, fixed `width`/`height`) and sealed `ButtonAction` (`ServiceAction`/`ToggleAction`/`NoAction`). Supports `button`, `horizontal-stack`, `vertical-stack`, `grid`, Bubble Card `sub-buttons`/`separator`/`media-player`/`select` (`SelectNode` for `select`/`input_select` entities: options/current from `HaApi.getStates()` at load, `<domain>.select_option` on choice, optimistic with revert; design D15) (row: power → `media_player.toggle`, previous, next, play/pause → `media_play_pause`; `hide.*_button` honoured), `custom:i18n-card` wrappers, generic fallback for unknown cards (typed objects → card dispatch, objects with supported `tap_action`/`hold_action` → buttons, button lists → row/grid; design D14), both `views[].cards` and `views[].sections[].cards`, both `perform-action` and legacy `call-service`. Cards without supported actions are dropped, never fatal. `i18n_catalogue.dart` scans the i18n-card resource's JS `CATALOGUE` literal (fetched via `lovelace/resources`; `data:` URLs decoded as UTF-8) — never fatal, falls back to readable keys. The user's real dashboard (`media-control`) is the fixture `test/fixtures/media_control.json`.
- `features/setup`, `features/remotes` — screens; `ConnectionForm` (shared by setup and settings) offers stored server, discovered servers (auto-disposed `discoveredServersProvider`, first auto-selected) and manual entry; state via Riverpod (`AsyncNotifier` for remotes).
- `app/` — root + routing (no complete config → setup screen); `desktop_window.dart` restores/saves window bounds (`window_manager` ^0.5.2 — not 0.6+ FFI rewrite; pure `core/window_bounds.dart`) before `runApp`; macOS window starts hidden via `hiddenWindowAtLaunch()` in `MainFlutterWindow.swift`.

## Repo notes

- Import Material/Cupertino **only** via `lib/ui/flutter_ui.dart`. Flutter 3.47+ deprecates the SDK `material.dart`/`cupertino.dart` for `material_ui`/`cupertino_ui`, but those have separate, incompatible types, and `adaptive_platform_ui` still uses the SDK ones. Never add `material_ui`/`cupertino_ui` alongside them.
- `adaptive_platform_ui` quirks: its widgets use `dart:io Platform.isIOS` (tests run as non-iOS, so the package always renders Material in tests; Cupertino tests exercise the app's own macOS path via `PlatformStyleScope`). `AdaptivePopupMenuButton.widget` is Android-only Material. The iOS text field doesn't pass controller text to `validator` (the `AppTextField` wrapper fixes this). Material `DropdownMenu` keeps the picked text even if the caller reverts the value, so `AppPicker` resyncs its text controller to `value` after every build.
- Riverpod 3 retries failing providers by default; `configProvider`/`remotesProvider` disable that (`retry: _noRetry`).
- Dart SDK constraint `^3.14.0`; Flutter stable 3.50.
- macOS Runner is signed with "Apple Development" + team (not ad-hoc): the legacy keychain and the sandbox container are bound to the code-signing requirement, and ad-hoc builds change it every build (password prompt each start). Changing the identity triggers a one-time system consent for the container — the app hangs in `_libsecinit_appsandbox` until the user answers it.
