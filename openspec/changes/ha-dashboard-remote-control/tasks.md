## 1. Project setup

- [x] 1.1 Add dependencies `adaptive_platform_ui` (^1.0.2), `flutter_riverpod`, `flutter_secure_storage`, `shared_preferences`, `http`, `web_socket_channel`, `material_design_icons_flutter`, `flutter_localizations` and run `flutter pub get`
- [x] 1.2 Create folder structure `lib/app`, `lib/ui`, `lib/core`, `lib/ha`, `lib/dashboard`, `lib/features/setup`, `lib/features/remotes` and matching `test/` folders
- [x] 1.3 Replace counter template in `lib/main.dart` with `ProviderScope` + placeholder root widget; delete template `test/widget_test.dart`
- [x] 1.4 Android: add `INTERNET` permission and a cleartext network-security config for local hosts; set `minSdk` required by secure storage; confirm Gradle uses JVM 17
- [x] 1.5 iOS: set deployment target 15.0 in `Podfile` and Runner (`IPHONEOS_DEPLOYMENT_TARGET`)
- [x] 1.6 iOS: add `NSLocalNetworkUsageDescription` and ATS `NSAllowsLocalNetworking` to `Info.plist`
- [x] 1.7 macOS: add `com.apple.security.network.client` entitlement (Debug + Release; legacy keychain instead of keychain-access-groups, see design D8); add ATS local-networking key
- [ ] 1.8 Linux: add `libsecret-1-dev` note to README and verify `flutter build linux` links libsecret
- [ ] 1.9 Windows: verify `flutter build windows` succeeds with the new plugins

## 2. Platform UI layer

- [x] 2.1 Implement `PlatformStyle` (`cupertino` for iOS/macOS, `material` for Android/Windows/Linux) with a test override (`InheritedWidget` or provider)
- [x] 2.2 Define Material 3 light/dark `ThemeData` (`useMaterial3: true`, shared seed color) and Cupertino light/dark `CupertinoThemeData`
- [x] 2.3 Implement `AppShell`: `AdaptiveApp` with both theme pairs, `themeMode: system` and localization delegates; `CupertinoApp` on macOS
- [x] 2.4 Implement `AppScaffold` + app bar spec (title, actions): `AdaptiveScaffold`/`AdaptiveAppBar`, macOS → `CupertinoPageScaffold`/`CupertinoNavigationBar`
- [x] 2.5 Implement `AppButton` (filled, plain, icon): `AdaptiveButton`, macOS → `CupertinoButton`
- [x] 2.6 Implement `AppTextField` (label, error text, obscure): `AdaptiveTextFormField`, macOS → `CupertinoTextFormFieldRow`
- [x] 2.7 Implement `AppAlert.confirm()`: `AdaptiveAlertDialog`, macOS → `CupertinoAlertDialog`
- [x] 2.8 Implement `AppNotification.error()`: `AdaptiveSnackBar`, macOS → Cupertino-styled overlay toast
- [x] 2.9 Implement `AppMenu` (list of labelled items): `AdaptivePopupMenuButton`, macOS → `CupertinoActionSheet`
- [x] 2.10 Implement `AppProgress` with `CircularProgressIndicator.adaptive()`
- [x] 2.11 Widget-test each wrapper with both `PlatformStyle` overrides: Cupertino widget types for `cupertino`, Material widget types for `material`
- [x] 2.12 Widget-test `AppShell` switches to dark theme when platform brightness is dark

## 3. Core: config & storage

- [x] 3.1 Create `AppConfig` model (serverUrl, username, password, dashboardName, resolvedUrlPath) with `isComplete`
- [x] 3.2 Implement `normalizeServerAddress()` (bare host → `http://host:8123`, keep full URLs, reject malformed) with unit tests for each spec scenario
- [x] 3.3 Define `SecureConfigStore` interface + `FlutterSecureConfigStore` implementation (read/write/clear config and tokens)
- [x] 3.4 Add `InMemorySecureConfigStore` fake for tests and a unit test for write/read/clear
- [x] 3.5 Map secure-storage platform exceptions to a `SecureStorageUnavailable` error (no fallback)
- [x] 3.6 Define typed errors: `ServerUnreachable`, `InvalidCredentials`, `MfaNotSupported`, `DashboardNotFound`, `DashboardNotStored`, `ServiceCallFailed`

## 4. HA authentication

- [x] 4.1 Create `HaTokens` model (access, refresh, expiresAt) with JSON (de)serialization and `expiresWithin(Duration)`
- [x] 4.2 Implement `AuthClient.startLoginFlow()` (`POST /auth/login_flow`) with fixed `client_id`/`redirect_uri`
- [x] 4.3 Implement `AuthClient.submitCredentials()` mapping `create_entry` → code, `invalid_auth` → `InvalidCredentials`, other `form` step → `MfaNotSupported`
- [x] 4.4 Implement `AuthClient.exchangeCode()` (`grant_type=authorization_code`)
- [x] 4.5 Implement `AuthClient.refresh()` (`grant_type=refresh_token`); map HTTP 400 to `RefreshRejected`
- [x] 4.6 Map socket/timeout errors in `AuthClient` to `ServerUnreachable`
- [x] 4.7 Unit-test `AuthClient` with `MockClient` for success, invalid auth, MFA step and unreachable
- [x] 4.8 Implement `AuthSession.validAccessToken()`: refresh if expiring within 60 s, share one in-flight refresh, persist new tokens
- [x] 4.9 Add re-login fallback in `AuthSession` when refresh is rejected; surface `InvalidCredentials` if re-login fails
- [x] 4.10 Unit-test `AuthSession` for expiry refresh, concurrent refresh (single request) and refresh→re-login paths

## 5. HA WebSocket client

- [x] 5.1 Implement `HaWebSocket.connect()` with `auth_required` → `auth` → `auth_ok` handshake
- [x] 5.2 Add message-id counter and `Completer` map for `sendCommand()` with result/error mapping
- [x] 5.3 Handle `auth_invalid`: refresh token and reconnect once, then fail
- [x] 5.4 Add reconnect-on-demand: if closed when `sendCommand()` is called, reconnect then send once
- [x] 5.5 Unit-test `HaWebSocket` with a fake channel: handshake, id correlation, error result, auth_invalid retry
- [x] 5.6 Add `HaApi` facade: `listDashboards()`, `getLovelaceConfig(urlPath)`, `getStates()`, `callService(domain, service, data, target)`
- [x] 5.7 Map `config_not_found` from `lovelace/config` to `DashboardNotStored`

## 6. Dashboard parsing

- [x] 6.1 Define sealed `RemoteNode` (`RowNode`, `ColumnNode`, `GridNode`, `ButtonNode`) and `Remote` (name, path, root)
- [x] 6.2 Define sealed `ButtonAction` (`ServiceAction`, `ToggleAction`, `NoAction`)
- [x] 6.3 Implement tap-action parser for `perform-action` and legacy `call-service` (service split, `data`/`service_data`, `target`) with tests
- [x] 6.4 Implement `toggle` and unsupported actions (`navigate`, `url`, `more-info`, missing) → `NoAction`, with tests
- [x] 6.5 Implement `button` card → `ButtonNode` (name fallback to friendly name/entity id, icon, `show_name`, `show_icon`, hold-repeat flag)
- [x] 6.6 Implement `horizontal-stack`/`vertical-stack`/`grid` recursion; ignore unsupported cards
- [x] 6.7 Implement view → `Remote` (title → path → "Remote N"), skip `visible: false` and button-less views, support `sections[].cards`
- [x] 6.8 Add JSON fixtures (masonry, sections, nested stacks, mixed unsupported cards) and parser tests for each spec scenario
- [x] 6.9 Implement `resolveDashboard()` (url_path → title → `default`/`lovelace` → direct fallback) with tests
- [x] 6.10 Implement `RemotesRepository.load()` combining resolve, config, states and parser

## 7. App wiring & routing

- [x] 7.1 Create Riverpod providers for config store, `AuthSession`, `HaWebSocket`, `HaApi`, `RemotesRepository`
- [x] 7.2 Create `remotesProvider` (`AsyncNotifier`) with `reload()`
- [x] 7.3 Mount `AppShell` as root and implement startup routing: complete config → remotes screen, else setup screen (pre-filled with stored values)
- [x] 7.4 Route `InvalidCredentials` raised during normal use to settings screen with error
- [x] 7.5 Close WebSocket on app background; reconnect on foreground and reload if background > 10 min

## 8. Setup & settings UI

- [x] 8.1 Build setup form from `AppScaffold`/`AppTextField`/`AppButton` with four fields, required-field validation and obscured password
- [x] 8.2 Add address normalization validation and plain-HTTP warning banner
- [x] 8.3 Implement submit: verify (login + resolve + load) with `AppProgress`; persist only on success
- [x] 8.4 Show distinct messages for unreachable, invalid credentials, MFA, dashboard not found/not stored, secure storage unavailable
- [x] 8.5 Build settings screen reusing the form (edit + re-verify) with a sign-out button
- [x] 8.6 Implement sign-out confirmation with `AppAlert.confirm()` that clears storage/tokens and navigates to setup
- [x] 8.7 Widget-test setup form under both `PlatformStyle`s: empty-field errors, HTTP warning, error message on failed verify

## 9. Remote rendering UI

- [x] 9.1 Build remotes screen with `AppScaffold` (current remote name as title, reload and settings actions)
- [x] 9.2 Add `PageView` + `AppMenu` remote selector in the app bar, synced to the current remote
- [x] 9.3 Add ←/→ keyboard shortcuts for switching remotes on desktop
- [x] 9.4 Persist and restore last shown remote via `shared_preferences`
- [x] 9.5 Implement `RowNode`/`ColumnNode` widgets
- [x] 9.6 Implement `GridNode` widget using `LayoutBuilder` so all columns fit without overflow
- [x] 9.7 Implement MDI icon lookup with fallback icon
- [x] 9.8 Implement `RemoteButton` on top of `AppButton` (icon/name visibility, ≥48×48 target, disabled style)
- [x] 9.9 Add loading (`AppProgress`), empty and error-with-retry states; add pull-to-refresh (Material `RefreshIndicator` / `CupertinoSliverRefreshControl`)
- [x] 9.10 Widget-test: swipe/select changes remote, hidden name, unknown icon fallback, narrow-screen grid has no overflow
- [x] 9.11 Widget-test navigation from app-bar actions (settings) works with the iOS fixed toolbar context rules

## 10. Command execution

- [x] 10.1 Implement `CommandExecutor.execute(ButtonAction)` mapping `ServiceAction` → `call_service`, `ToggleAction` → `homeassistant.toggle`, `NoAction` → no-op
- [x] 10.2 Serialize presses through a queue so they are sent in order
- [x] 10.3 Unit-test executor: send_command payload, toggle payload, disabled no-op, ordering of rapid presses
- [x] 10.4 Wire button tap to executor with pressed state and haptic feedback on iOS/Android
- [x] 10.5 Show `AppNotification.error()` "<button>: <reason>" on `ServiceCallFailed`/`ServerUnreachable`
- [x] 10.6 Implement hold-to-repeat (500 ms delay, 250 ms interval, stop on release) for buttons with identical hold/tap action
- [x] 10.7 Widget-test hold-to-repeat timing with fake async

## 11. Verification

- [x] 11.1 Run `flutter analyze` and `flutter test`; fix issues
- [ ] 11.2 Manual test against a real HA instance on macOS: Cupertino look in light and dark, setup, swipe remotes, send command, wrong password, unknown dashboard
- [ ] 11.3 Manual smoke test on iOS simulator (Cupertino; iOS 26 and an iOS 18 runtime if available) and Android emulator (Material 3), LAN HTTP server
- [ ] 11.4 Build and run smoke test on Linux and Windows: Material 3 look, secure storage works, no `MissingPluginException` from `adaptive_platform_ui`
- [x] 11.5 Update README with setup instructions, dashboard authoring example and platform prerequisites (iOS ≥ 15, libsecret on Linux)

## 12. Server discovery (mDNS)

- [x] 12.1 Add `bonsoir` (^7.1.6) and run `flutter pub get`; add `NSBonjourServices` (`_home-assistant._tcp`) to iOS and macOS `Info.plist`, plus `NSLocalNetworkUsageDescription` on macOS
- [x] 12.2 Create `DiscoveredServer` and `HaDiscovery` interface in `lib/ha/discovery.dart`; implement pure `discoveredServerFrom(txt, host, port)` (URL: `internal_url` → `base_url` → `http://host:port`; id: `uuid` → `host:port`) with unit tests
- [x] 12.3 Implement `BonsoirHaDiscovery` in `lib/core/`: browse `_home-assistant._tcp`, resolve, de-duplicate by id, emit list in discovery order, stop on cancel; map browse errors to a `DiscoveryUnavailable` error
- [x] 12.4 Add an auto-disposed `discoveredServersProvider` (`StreamProvider`) and a fake `HaDiscovery` for tests
- [x] 12.5 Implement `AppPicker` wrapper (Material `DropdownMenu`; Cupertino row + `CupertinoActionSheet`) and widget-test it under both `PlatformStyle`s
- [x] 12.6 Setup form: replace the address field with the server picker (stored server, discovered servers, "Enter address manually"); auto-select the first entry while none is selected; show the address field only for manual entry
- [x] 12.7 Add searching state, 5 s "no server found" hint and discovery-unavailable hint; keep HTTP warning and verification working for the picked URL
- [x] 12.8 Widget-test setup/settings: first discovered server auto-selected, later results keep the selection, stored server first in settings, manual entry validation, discovery failure falls back to manual
- [x] 12.9 Update README (Avahi on Linux, discovery limits) and CLAUDE.md architecture notes

## 13. Bubble Card and i18n-card dashboards

- [x] 13.1 Extend the model: `HeadingNode`, `RowNode.centered`, `ButtonNode.holdAction`/`width`/`height`; keep existing constructors source-compatible
- [x] 13.2 Implement `lib/dashboard/i18n_catalogue.dart`: extract `CATALOGUE` from module source, pick language (`de-CH` → `de` → `en`), deep-translate `t:` strings with per-card overrides and readable-key fallback; unit tests with the real resource text as fixture
- [x] 13.3 Parse `custom:i18n-card` (translate then parse `card`) and Bubble Card `sub-buttons` (list and main/bottom forms, groups, fixed sizes) and `separator`; parse `hold_action`; fixture test with the user's `media-control` dashboard (3 remotes, expected rows/buttons/actions)
- [x] 13.4 Repository: load `lovelace/resources`, decode `data:` URLs or fetch module URLs, build the catalogue; pass device languages from the app layer; failures fall back silently; tests
- [x] 13.5 Render `HeadingNode` and centred fixed-size rows; widget test for a D-pad row without overflow on a 360 px screen
- [x] 13.6 Long press sends `holdAction` once; route tap/hold actions through the executor; widget test
- [x] 13.7 Run analyze/tests; check against the real dashboard on macOS; update README authoring section and CLAUDE.md
- [x] 13.8 Bubble Card `media-player` → power key (`media_player.toggle`), honouring `hide.power_button`; update fixture tests
- [x] 13.9 Bubble Card `media-player` row: add previous, next and play/pause keys (honouring `hide.*_button`); tests and docs

## 14. Desktop polish

- [x] 14.1 macOS: sign the Runner target with an "Apple Development" identity and team so the keychain access granted once survives rebuilds (no password prompt on every start)
- [x] 14.2 Add `window_manager` (^0.5.2); create pure `WindowBounds` (JSON, visibility/size check against display areas) with unit tests
- [x] 14.3 Restore bounds before `runApp` on desktop (default 440×800 centred); save on move/resize/maximize (debounced) and on close; macOS hidden at launch
- [x] 14.4 Verify on macOS (resize, move, quit, restart); update README/CLAUDE.md

## 15. Generic button recognition

- [x] 15.1 Parser: walk unknown cards (and unknown Bubble Card types) generically — typed objects via card dispatch, objects with supported tap/hold actions as buttons, entity inherited, lists of buttons as rows (>5 → grid), `title`/`heading` as heading
- [x] 15.2 Tests: chips-style action list, wrapper around known cards, tile with own action, nested entity inheritance, no-action cards still ignored, media-control fixture unchanged
- [x] 15.3 Run analyze/tests; update README authoring section and CLAUDE.md

## 16. Selectors (Bubble Card `select`)

- [x] 16.1 `HaApi.getStates()` (entity id → state + attributes) replacing the separate friendly-name call; repository passes states to the parser; tests
- [x] 16.2 Model `SelectNode`; parse Bubble `select` cards for `select`/`input_select` entities (name fallback, options/current from state, disabled without state); views with only selectors kept; fixture test for DMP-A6
- [x] 16.3 Render selectors with `AppPicker` (icon + label); choosing sends `<domain>.select_option`, optimistic update, revert and error on failure; widget tests in both styles
- [x] 16.4 Run analyze/tests; check DMP-A6 against the real dashboard; update README and CLAUDE.md
