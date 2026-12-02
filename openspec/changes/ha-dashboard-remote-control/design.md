## Context

The repository is a fresh `flutter create` scaffold (`lib/main.dart` counter template, `material_ui` package, Dart SDK ^3.14) with platform folders for iOS, Android, Linux, Windows and macOS. There are no existing specs or app code.

Home Assistant (HA) already models "remotes" well enough: users build a Lovelace dashboard where each **view** is a device remote and each **button card** has a `tap_action` such as `perform-action: remote.send_command` with a `command`. The app reuses that configuration instead of inventing its own format, so remotes are authored once in HA and appear everywhere.

Constraints:
- HA's REST/WebSocket APIs accept bearer tokens, not user name/password. The requirement to log in with user name/password means the app must drive HA's auth login flow itself.
- The dashboard config is only available over the WebSocket API (`lovelace/config`).
- Credentials must live in each platform's secure store.
- The UI must follow each platform's UI language via `adaptive_platform_ui` (Cupertino on iOS/macOS, Material 3 on Android/Windows/Linux). Version 1.0.2 registers native code for iOS and Android only, and every widget picks its style with `dart:io Platform.isIOS`, falling back to Material on all other platforms. Windows and Linux get Material 3 as required. macOS gets Material too, which breaks the requirement, and the Flutter `TargetPlatform` override cannot change that.

## Goals / Non-Goals

**Goals:**
- One Flutter codebase producing native apps for all five desktop/mobile targets.
- Remote pages derived 1:1 from dashboard views; button presses executed by HA.
- Credentials and tokens only in secure storage; silent token renewal.
- Low press-to-command latency on a LAN (single persistent WebSocket).
- Pure-Dart, unit-testable parsing and auth logic, separated from UI.
- Platform UI language on every screen: Cupertino on iOS/macOS, Material 3 on Android/Windows/Linux, light and dark.

**Non-Goals:**
- Full Lovelace rendering, live entity state, dashboard editing.
- MFA, browser OAuth, long-lived tokens, multiple servers (see proposal).

## Decisions

### D1. Architecture: layered feature modules
```
lib/
  app/            app root, router
  ui/             platform UI layer: style detection, themes, adaptive widget wrappers (D10)
  core/           config model, secure storage wrapper, URL normalization, errors
  ha/             auth client (REST), websocket client, HA API facade, server discovery (D11)
  dashboard/      Lovelace JSON → RemoteModel parser, repository
  features/setup/ setup + settings screens
  features/remotes/ remotes pager, button widgets, layout widgets
```
`ha/` and `dashboard/` have no Flutter imports so they run in plain `dart test`. *Alternative*: single-folder MVP — rejected; auth and parsing are the risky parts and need isolated tests.

### D2. State management: Riverpod (`flutter_riverpod`)
Providers for config, auth session, websocket connection and remotes (`AsyncNotifier`). Gives async loading/error states and easy overrides in tests. *Alternatives*: `provider`/`ChangeNotifier` (more boilerplate for async + DI), Bloc (heavier than needed).

### D3. Authentication via HA login flow
1. `POST /auth/login_flow` `{client_id, handler: ["homeassistant", null], redirect_uri}`
2. `POST /auth/login_flow/{flow_id}` `{username, password, client_id}` → `type: create_entry`, `result: <code>`
3. `POST /auth/token` `grant_type=authorization_code&code=…&client_id=…` → `access_token`, `refresh_token`, `expires_in`
4. Refresh: `grant_type=refresh_token&refresh_token=…&client_id=…`

`client_id` is a fixed app URL (IndieAuth requires a URL; `redirect_uri` must share its host). A `form` result with `errors.base == invalid_auth` maps to invalid credentials; a further `form` step (MFA) maps to "MFA not supported". The refresh token is stored so the password is only re-sent when the refresh token is revoked. *Alternative*: long-lived access token entered by user — simpler and avoids storing the password, but contradicts the requirement; noted as a future option.

### D4. Single persistent WebSocket for config and commands
`web_socket_channel` to `ws(s)://host/api/websocket`; message-id correlation with `Completer`s; `auth_required → auth → auth_ok`. Used for `lovelace/dashboards/list`, `lovelace/config` and `call_service`. Reconnect on drop with exponential back-off while the app is foregrounded; close when backgrounded. *Alternative*: REST `POST /api/services/...` for presses — extra TLS/HTTP handshake per press on slow links, and the WebSocket is needed anyway for the config.

### D5. Dashboard resolution
Call `lovelace/dashboards/list`, match the entered name against `url_path` then `title` (case-insensitive); `default`/`lovelace` → `url_path: null`. If listing fails (e.g. permission), try the entered value directly as `url_path`. The name is resolved on every load (not persisted), so renamed dashboards keep working.

### D6. Parser → sealed `RemoteNode` tree
```
sealed class RemoteNode
  RowNode(children, centered) | ColumnNode(children) | GridNode(columns, square, children)
  HeadingNode(text, icon)
  ButtonNode(name, icon, showName, showIcon, action, holdAction, holdRepeats, width, height)
sealed class ButtonAction
  ServiceAction(domain, service, data, target) | ToggleAction(entityId) | NoAction
```
The parser walks `views[].cards` and `views[].sections[].cards`, recurses into stacks/grids, maps Bubble Card sub-buttons/separators and i18n-card wrappers (D12), recognises buttons in any other card generically (D14), and returns `List<Remote>`. Entity friendly names (for fallback labels) come from one `get_states` call. Pure function, fixture-driven tests.

### D7. Icons
The font comes from `flutter_mdi_icons` (MDI 7.4.47). That package has no name lookup, so `tool/generate_mdi_icon_map.py` generates `mdi_icon_map.g.dart`, a `const Map<String, IconData>` of all MDI names and aliases from MDI's `meta.json`. Being `const`, it keeps release builds' icon tree-shaking working. Unknown names fall back to `Icons.radio_button_unchecked`. *Rejected*: `material_design_icons_flutter` (last release 2023) no longer compiles, because `IconData` is a `final` class since Flutter 3.47.

### D8. Secure storage
`flutter_secure_storage` (Keychain on iOS/macOS, EncryptedSharedPreferences/Keystore on Android, Windows Credential/DPAPI, libsecret on Linux). All config values (not only secrets) go there to keep one source; last-shown remote goes to `shared_preferences`. A thin `SecureConfigStore` wraps it so tests use an in-memory fake. On macOS it uses the legacy keychain (`usesDataProtectionKeychain: false`), because the data-protection keychain needs the `keychain-access-groups` entitlement and a provisioning profile that ties development builds to one Mac. The legacy keychain grants access per code-signing designated requirement, so ad-hoc signed builds (requirement = `cdhash`, new on every build) made macOS ask for the login password on every start; the Runner target is therefore signed with an "Apple Development" identity and team, whose requirement (bundle id + certificate) is stable, and one "Always Allow" lasts across rebuilds. The legacy keychain rejects `kSecMatchLimitAll` queries that return data (errSecParam, -50), so the store never calls `readAll`/`deleteAll`; it reads and deletes its known keys one by one.

### D9. Navigation & UI
`PageView` per remote, inside the platform scaffold from D10. The remote selector is a popup menu in the app bar (`AdaptivePopupMenuButton`); unlike a tab strip or segmented control it works for any number of remotes on both UI languages. Keyboard shortcuts (←/→) on desktop. Layout widgets map 1:1 to nodes; grid uses `LayoutBuilder` to size cells so columns always fit. Remote buttons use the D10 button wrapper with a pressed state; `HapticFeedback.lightImpact` on iOS/Android only. Errors use the D10 notification wrapper (`AdaptiveSnackBar`).

### D10. Platform UI layer over `adaptive_platform_ui`
All feature code builds UI only through `lib/ui/`, never through `adaptive_platform_ui`, Material or Cupertino directly. Flutter 3.47+ deprecates `package:flutter/material.dart`/`cupertino.dart` in favour of `material_ui`/`cupertino_ui`, whose types (`ThemeData`, `Theme`, …) are separate copies. `adaptive_platform_ui` 1.0.2 still uses the SDK libraries, so the app does too: they are imported only via `lib/ui/flutter_ui.dart`, which silences the deprecation in one place and makes a later migration a one-file change.
- `PlatformStyle.of(context)` → `cupertino` (iOS, macOS) or `material` (Android, Windows, Linux); tests can override it via an `InheritedWidget`/provider.
- `AppShell`: `AdaptiveApp` with a Material 3 `ThemeData(useMaterial3: true, colorSchemeSeed: …)` light/dark pair and a `CupertinoThemeData` light/dark pair, `themeMode: system`. On macOS it builds `CupertinoApp` with the same Cupertino themes instead.
- Wrappers `AppScaffold`, `AppBarSpec`, `AppButton`, `AppTextField`, `AppAlert`, `AppNotification`, `AppMenu`, `AppPicker`, `AppProgress`: on iOS/Android/Windows/Linux they delegate to the matching `Adaptive*` widget; on macOS they render the Flutter Cupertino equivalent (`CupertinoPageScaffold`, `CupertinoNavigationBar`, `CupertinoButton`, `CupertinoTextField`, `CupertinoAlertDialog`, a Cupertino-styled overlay toast, `CupertinoActionSheet`/pull-down menu). `AppProgress` uses `CircularProgressIndicator.adaptive()` everywhere, because the package has no progress widget.
- `AppPicker` (labelled single-choice drop-down) has no `adaptive_platform_ui` counterpart: Material builds `DropdownMenu`; Cupertino (iOS, macOS) builds a form row showing the selected label that opens a `CupertinoActionSheet` with the choices.
- `AdaptivePopupMenuButton.widget` renders Material only on Android (Windows/Linux get the iOS action sheet), so `AppMenu` uses the package on iOS/Android and its own Material `PopupMenuButton` elsewhere.
- Avoid experimental/iOS-26-only APIs (`IOS26NativeSearchTabBar`); use the fixed native toolbar only after the GoRouter/Navigator check in tasks.

*Alternatives*: use the package as is (macOS would be Material, which breaks the requirement); drop the package and wrap Flutter widgets on all platforms (loses iOS 26 Liquid Glass native controls); `macos_ui` for an AppKit look (not Cupertino, extra dependency; non-goal).

### D11. Server discovery over mDNS with `bonsoir`
Home Assistant's zeroconf integration announces `_home-assistant._tcp` with TXT records `location_name`, `uuid`, `version`, `internal_url`, `external_url` and `base_url`. `bonsoir` (7.x) browses it through each platform's native service: `NsdManager` on Android, `NWBrowser` on iOS/macOS, the DNS-SD API on Windows and Avahi over D-Bus on Linux.
- `lib/ha/discovery.dart`: `HaDiscovery` interface (`Stream<List<DiscoveredServer>> browse()`), `DiscoveredServer(id, name, url)`, and a pure `discoveredServerFrom(txt, host, port)` that picks the URL (`internal_url` → `base_url` → `http://host:port`) and id (`uuid` → `host:port`). `BonsoirHaDiscovery` lives in `lib/core/` next to the secure-storage adapter, so `ha/` stays free of Flutter plugins (D1); it resolves each found service, de-duplicates by id and emits the list in discovery order.
- An auto-disposed Riverpod `StreamProvider` runs the browse only while the setup or settings screen watches it; leaving the screen stops it.
- Setup/settings build the drop-down entries as: stored server (if any), discovered servers, "Enter address manually". The form auto-selects the first entry while nothing is selected and never overrides an existing selection. The selected entry's URL feeds the existing verification flow, so normalization, HTTP warning and verification stay unchanged.
- Platform config: `NSBonjourServices = [_home-assistant._tcp]` plus `NSLocalNetworkUsageDescription` in the iOS and macOS `Info.plist` (required for browsing on iOS 14+ and macOS 15+); the macOS sandbox already has `network.client`; Android needs no extra permission for `NsdManager`; Linux needs `avahi-daemon`.

*Alternatives*: `multicast_dns` (pure Dart, opens raw multicast sockets: on iOS this needs Apple's restricted `com.apple.developer.networking.multicast` entitlement, and it competes with the system responder); `nsd` (no Linux support).

### D12. Bubble Card sub-buttons and i18n-card
Real remote dashboards are often built from `custom:bubble-card` (`card_type: sub-buttons`) instead of `button` cards, wrapped in a small `custom:i18n-card` that replaces `t:<key>` strings with translations.
- **Sub-buttons**: `sub_button` is either a list (one row) or `{main: [...], bottom: [...]}`. Entries with a `group` list are rows of buttons; plain entries are single buttons. Each entry maps to a `ButtonNode`: `name`, `icon`, `show_name` (default false when an icon is set, as in Bubble Card), `show_icon`, `tap_action`, `hold_action`; `width`/`custom_height` become fixed sizes when `fill_width: false`. A row whose buttons all have fixed widths is a centred `RowNode`; otherwise buttons share the width. `css_class`, `styles`, `justify_content` and `grid_options` are ignored. `separator` → `HeadingNode`. `media-player` → one centred row of 64×64 keys in Bubble Card's order: power (`media_player.toggle`), previous (`media_previous_track`), next (`media_next_track`), play/pause (`media_play_pause`). Bubble Card picks `turn_on`/`turn_off` and `media_play`/`media_pause` from live state and shows previous/next only while media is active; the app has no live state, so it uses the toggling services and always shows the keys. Each key is omitted with its `hide.<name>_button`; the volume button (a slider) is not mapped. Other card types (`select`, …) are dropped.
- **Hold action**: `ButtonNode.holdAction` is the parsed `hold_action` when it is supported and differs from the tap action; the button sends it once on long press. Identical hold/tap keeps hold-to-repeat.
- **i18n-card**: the card's `card` is deep-translated before parsing, matching the card's own `translate()`. `RemotesRepository.load` also calls `lovelace/resources`, finds the module that defines `CATALOGUE` (decoding `data:…;base64,` URLs, or fetching a server-relative/absolute URL over HTTP), and extracts the `CATALOGUE` object literal with a small tolerant scanner (language blocks, `key: "string"` pairs, quoted or bare keys). The language list comes from the device locale (`de-CH` → `de` → `en`). Any failure yields an empty catalogue; keys then fall back to readable text. `lib/dashboard/i18n_catalogue.dart` holds the pure extraction and translation code.

*Alternatives*: run the i18n-card JavaScript (needs a JS engine; overkill); readable keys only (no German labels); support `custom:button-card` instead (not what the user's dashboard uses).

### D13. Desktop window size and position
`window_manager` ^0.5.2 (classic method-channel plugin for macOS/Windows/Linux; 0.6+ is a fresh FFI rewrite, avoided for now). Before `runApp`, `lib/app/desktop_window.dart` reads the saved `WindowBounds` (`x`, `y`, `width`, `height`, `maximized`; JSON in `shared_preferences`, not secret), checks them against the displays' visible areas from `screen_retriever` (at least a 100×40 strip of the title area must be on one display, and the size is capped to that display), and applies them via `waitUntilReadyToShow`; otherwise the window opens at 440×800, centred. A `WindowListener` saves (debounced 500 ms) on move/resize end, maximize/unmaximize, and on close (`setPreventClose(true)`, save, `destroy()`). Bounds are only taken while the window is neither maximized nor full screen, so un-maximizing after a restart returns to the last normal frame. macOS starts the window hidden (`hiddenWindowAtLaunch()` in `MainFlutterWindow.order`) so it does not jump; Windows/Linux runners already show the window on Flutter's first frame, which comes after the bounds are applied. `lib/core/window_bounds.dart` holds the pure model and the visibility check.

*Alternatives*: `window_manager` 0.7 (new FFI backend, released days ago); native code per platform (three implementations to maintain).

### D14. Generic button recognition in unknown cards
Lovelace has no common schema for "button", but actions are standard: every card that does something on tap has a `tap_action`/`hold_action` in the same format. Cards the parser does not know (including other Bubble Card types) are therefore walked as JSON:
- a nested object with a string `type` is a card and goes through the normal card dispatch, so known cards inside unknown wrappers (`conditional`, `custom:mod-card`, `custom:layout-card`, …) keep their layout;
- an object whose `tap_action` or `hold_action` is supported (D6 actions) becomes a `ButtonNode` (`name` → `label` → friendly name → entity, `icon`, `show_name`/`show_icon`); `entity` is inherited from the nearest enclosing object for `toggle`. Its contents are not walked further;
- the unknown card itself becomes a button first when it has a supported action, then its other values are walked;
- a list of buttons becomes a row (more than five: a 4-column grid); mixed lists and objects with several results become columns; a card's `title`/`heading` becomes a `HeadingNode` above its buttons.
Objects without supported actions (`more-info`, `navigate`, none) yield nothing, so graphs, tiles and selects stay invisible. Visibility `conditions` are not evaluated (no live state), so conditional content is always shown.

*Alternatives*: per-card adapters only (every new custom card needs code); render unknown cards via a webview (heavy, not native).

### D15. Selectors from Bubble Card `select` cards
`SelectNode(name, icon, entityId, options, current)` joins the tree. Options and the current option need entity state, so `HaApi.getStates()` replaces the friendly-name-only call: one `get_states` per load yields friendly names and, for `select`/`input_select` entities, `state` and `attributes.options`. The parser receives these states; the selector shows the state at load time and is refreshed by reload or pull-to-refresh (no state subscription, consistent with stateless buttons). Choosing sends `<domain>.select_option` through the same command path as buttons; the picker updates optimistically and reverts on error. Other `select` card targets (media player sources, climate modes) are left to the generic scan for now.

*Alternatives*: `subscribe_entities` for live state (more moving parts, deferred); a button per option (does not show the current choice, clutters the remote).

## Risks / Trade-offs

- [Storing the password on device] → Only in secure storage; normal operation uses refresh token; sign-out wipes everything; long-lived token option later.
- [Plain-HTTP LAN servers expose password] → Warning in setup; platform cleartext exceptions (Android `usesCleartextTraffic`, iOS/macOS ATS `NSAllowsLocalNetworking`) scoped as narrowly as possible.
- [Linux without Secret Service (headless/minimal WMs)] → Detect and show clear error; no insecure fallback.
- [macOS keychain needs signing/entitlements; sandbox blocks network] → Legacy keychain without `keychain-access-groups` (D8); add the `com.apple.security.network.client` entitlement.
- [mDNS does not reach HA behind routers, VLANs, guest Wi-Fi, VPNs or Docker without host networking; Linux needs a running Avahi daemon; iOS/macOS may deny local-network access] → Manual address entry stays available; browse failures show a hint instead of an error (D11).
- [Announced `internal_url`/`base_url` may be unset or stale] → Fall back to the resolved `host:port`; the user can still type an address.
- [Lovelace schema drift (e.g. `call-service` → `perform-action`, sections views)] → Accept both forms; ignore unknown cards rather than fail.
- [`lovelace/dashboards/list` may be restricted for non-admin users] → Fallback to treating input as `url_path` (D5).
- [Custom cards (e.g. `custom:button-card`) are common in remote dashboards] → Out of scope now; parser is extensible via new node mappers.
- [MFA-enabled users cannot log in] → Clear error; future: OAuth browser flow.
- [`adaptive_platform_ui` officially supports only iOS/Android; a widget could call its method channel on desktop and throw `MissingPluginException`] → Desktop builds go through Material fallbacks or D10's macOS Cupertino path; smoke-test every wrapper on macOS, Windows and Linux.
- [Package API changes often (many breaking renames before 1.0)] → Pin `^1.0.2`; only `lib/ui/` touches the package, so upgrades stay local.
- [iOS 26 fixed toolbar builds `leading`/actions above the navigator, so `Navigator.of(context)` there gets the wrong navigator] → Capture the page's context in callbacks; widget-test navigation from app-bar actions.
- [Package raises iOS minimum to 15.0] → Set Podfile/Xcode deployment target 15.0; iOS < 15 is unsupported.
- [macOS wrappers drift from package behavior] → Keep the wrapper API small (only widgets this app uses) and test both styles via the `PlatformStyle` override.

## Migration Plan

Greenfield app; no data migration. Rollout: build per platform from CI later; first release is side-loaded/dev builds.

## Open Questions

- Which `client_id` URL should identify the app to HA (e.g. project repository URL)? Must be a stable URL the user is comfortable showing in HA's "Refresh tokens" list.
- Should `custom:button-card` or `universal-remote-card` be supported in a follow-up change, given their popularity for remote layouts?
- Should the i18n language follow the HA user profile language (`frontend/get_user_data`) instead of the device language?
- Is a long-lived access token acceptable as an alternative login method for users with MFA?
- Should iOS 26+ use the package's native Liquid Glass toolbar (`useNativeToolbar`), or the classic Cupertino navigation bar for a consistent look across iOS versions?
- Which seed color / accent should the Material 3 and Cupertino themes share?
