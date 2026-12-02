## Why

Controlling TVs, receivers and other IR/RF devices through Home Assistant means opening the full HA frontend, which feels nothing like a remote. A cross-platform app turning an HA dashboard into native, swipeable remotes is faster, while HA stays the source of truth for layout and commands.

## What Changes

- Build a remote app for iOS, Android, Linux, Windows and macOS.
- Follow each platform's UI language using `adaptive_platform_ui`: Cupertino on iOS and macOS, Material 3 on Android, Windows and Linux.
- Add a first-run setup screen: the server is picked from Home Assistant instances discovered on the local network via mDNS (`_home-assistant._tcp`, first one pre-selected, manual address as fallback); user name, password and dashboard name are entered, verified against the server and kept in platform secure storage.
- Authenticate against Home Assistant with the user name/password via the HA login flow, and keep the resulting tokens refreshed.
- Load the configured Lovelace dashboard and treat each dashboard view (page) as one remote control.
- Render each remote as its own page; the user swipes or selects between remotes. Desktop windows reopen at their last size and position.
- On press, have Home Assistant perform the button's action (e.g. `remote.send_command`) and give feedback.
- Add a settings screen to edit the connection or sign out.

## Capabilities

### New Capabilities
- `connection-setup`: first-run onboarding, server discovery, input validation, secure persistence of server, credentials and dashboard name, and editing/resetting them later.
- `ha-authentication`: obtaining, refreshing and renewing Home Assistant access tokens from the stored user name and password.
- `dashboard-remote-loading`: fetching the dashboard configuration and converting each view into a remote model made of supported buttons and layout containers.
- `remote-rendering`: platform UI language, one page per remote, navigating between remotes, and rendering buttons with labels and icons.
- `remote-command-execution`: sending the button's action to Home Assistant and reporting the result to the user.

### Modified Capabilities
- _None_ (no existing specs).

## Non-goals

- Editing or creating dashboards/remotes inside the app — layout is authored in Home Assistant only.
- Faithful layout of arbitrary cards; unknown cards only contribute their actionable buttons.
- Multi-factor authentication, OAuth browser login and long-lived access tokens in this first version.
- Multiple Home Assistant servers or multiple dashboards at once.
- Live entity state; buttons are stateless, selectors show the state at load.
- Remote access setup (Nabu Casa, VPN); discovery across routers, VLANs or VPNs.
- Native AppKit (`macos_ui`) or Fluent (Windows) look; experimental iOS 26 widgets.
- Web build.

## Impact

- **Code**: replaces the `lib/main.dart` template; adds modules for platform UI, setup, auth, HA client, dashboard parsing and remotes, plus tests.
- **Dependencies** (new): `adaptive_platform_ui`, `flutter_secure_storage`, `http`, `web_socket_channel`, `bonsoir`, `window_manager`, Riverpod, an MDI icon package.
- **Platform config**: iOS 15.0, network entitlements, cleartext-HTTP and local-network settings, `NSBonjourServices`, keychain/libsecret, Avahi on Linux.
- **Home Assistant**: uses its zeroconf announcement, the auth API (`/auth/login_flow`, `/auth/token`) and WebSocket API (`lovelace/config`, `call_service`). No server-side integration required.
