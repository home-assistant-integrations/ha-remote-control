# ha_remote_control

Controlling TVs, receivers and other IR/RF devices through Home Assistant means opening the full HA frontend, which does not feel like a remote. A dedicated cross-platform app that turns an existing HA dashboard into native, swipeable remote controls gives a fast, phone- and desktop-friendly "remote" while keeping Home Assistant as the single source of truth for layout and commands.

Runs on iOS, Android, macOS, Windows and Linux. iOS and macOS use Cupertino widgets; Android, Windows and Linux use Material 3.

## Setup in the app

On first start the app asks for:

| Field | Example | Notes |
|---|---|---|
| Home Assistant server | `Home — http://192.168.1.10:8123` | Picked from the Home Assistant instances the app finds on the local network (mDNS/zeroconf, `_home-assistant._tcp`); the first one found is selected automatically. The URL is the instance's announced internal URL, else its base URL, else its address and port. |
| Address (manual) | `homeassistant.local`, `192.168.1.10:8123`, `https://ha.example.com` | Shown when you choose **Enter address manually…**, e.g. for remote access or when discovery finds nothing. Without a scheme the app uses `http://` and port `8123`. |
| User name / Password | your HA login | Stored only in the platform's secure storage (Keychain, Android Keystore, Windows Credential Manager, libsecret). Accounts with multi-factor authentication are not supported. |
| Dashboard | `dashboard-remotes` or `Remotes` | The dashboard's URL path or its title. `default` / `lovelace` selects the default dashboard. |

The app warns when the password would be sent over plain `http://`. The values are checked against Home Assistant (login and dashboard load) before they are saved. Settings (gear icon) lets you change them or sign out, which removes everything stored on the device; the saved server is listed first there.

On macOS, Windows and Linux the window reopens at its last size and position (saved in the app preferences; ignored if that spot is no longer on any display).

Discovery only works on the same network segment: it does not cross routers, VLANs, guest Wi-Fi or VPNs, and Home Assistant in Docker needs host networking to announce itself. iOS and macOS ask for local-network access on first use; if it is denied, or browsing fails, the app switches to manual entry.

## Authoring remotes in Home Assistant

Each **view** (page) of the dashboard becomes one remote, in view order. The view's title is the remote's name. Views marked `visible: false` and views without supported buttons are skipped. The dashboard must be in storage mode ("Take control"), not auto-generated.

Supported cards:

- `button`: one remote key. Uses `name` (falls back to the entity's friendly name), `icon` (`mdi:…`), `show_name` and `show_icon`.
- `horizontal-stack`, `vertical-stack`, `grid` (`columns`, `square`): layout, also nested.
- Sections views: each section's cards are laid out in a 4-column grid.
- [Bubble Card](https://github.com/Clooos/Bubble-Card) `custom:bubble-card`:
  - `card_type: sub-buttons`: every row of `sub_button.main`/`sub_button.bottom` (a `group` list, or a single entry) becomes a row of keys; a plain `sub_button` list is one row. Uses `name`, `icon`, `show_name` (default off when there is an icon), `show_icon`, `tap_action`, `hold_action`. Keys with `fill_width: false` keep their `width`/`custom_height` and the row is centred (e.g. a D-pad); otherwise keys share the width. Styles, `css_class` and `confirmation` are ignored.
  - `card_type: separator`: shown as a heading with its icon.
  - `card_type: media-player`: one row of keys for the card's `entity`, in Bubble Card's order: power (`media_player.toggle`), previous (`media_previous_track`), next (`media_next_track`), play/pause (`media_play_pause`). Each can be left out with `hide: {power_button: true}`, `previous_button`, `next_button`, `play_pause_button`. The app has no live state, so these keys are always shown and use the toggling services; the volume slider is not mapped.
  - `card_type: select` on a `select` or `input_select` entity: a drop-down with the entity's options (from its state when the remotes are loaded) and its current option; choosing one calls `select.select_option`/`input_select.select_option`. The label is the card's `name`, else the friendly name. If the device was off while loading, no option is preselected but choosing still works; pull to refresh (or Reload) to update the shown option. `select` cards on other entities (media player sources, …) are not supported.
  - Other Bubble Card types are scanned like any other card (below).
- `custom:i18n-card` (a wrapper whose `card` uses `"t:<key>"` texts): the wrapped card is used with its texts translated into the device language (`de-CH` → `de` → `en`). Translations come from the card's own `translations:` option, then from the `CATALOGUE` object in the i18n-card dashboard resource (inline `data:` resource or a file whose URL contains `i18n`). Unknown keys are shown as readable text (`volume_down` → "Volume down").

Any other card (Mushroom chips, `tile`, `conditional`, `custom:layout-card`, …) is scanned generically:

- nested objects with a `type` are parsed as cards, so known cards inside unknown wrappers keep their layout;
- every object with a supported `tap_action`/`hold_action` (`perform-action`, `call-service`, `toggle`) becomes a key, named by `name`, `label`, the entity's friendly name or the entity id, with its `icon`; `toggle` uses the nearest enclosing `entity`;
- a list of keys is one row (more than five: a 4-column grid), and the card's `title`/`heading` is shown above them.

Cards without such actions (graphs, plain tiles) are ignored. Visibility `conditions` are not evaluated, so conditional content is always shown.

Supported `tap_action`s: `perform-action` (or legacy `call-service`) with `data`/`service_data` and `target`, and `toggle` on the card's `entity`. Buttons with any other action (`navigate`, `more-info`, `url`, none) are shown disabled. A button whose `hold_action` is identical to its `tap_action` repeats while held (after 500 ms, every 250 ms). A different supported `hold_action` (e.g. a long-press button entity) is sent once after holding 500 ms, instead of the tap action.

```yaml
title: Remotes
views:
  - title: TV
    path: tv
    cards:
      - type: grid
        columns: 3
        cards:
          - type: button
            name: Power
            icon: mdi:power
            tap_action:
              action: perform-action
              perform_action: remote.send_command
              target:
                entity_id: remote.living_room_tv
              data:
                command: power
          - type: button
            name: Vol +
            icon: mdi:volume-plus
            tap_action:
              action: perform-action
              perform_action: remote.send_command
              target:
                entity_id: remote.living_room_tv
              data:
                command: volume_up
            hold_action:  # same as tap_action -> repeats while held
              action: perform-action
              perform_action: remote.send_command
              target:
                entity_id: remote.living_room_tv
              data:
                command: volume_up
          - type: button
            name: Amp
            icon: mdi:amplifier
            entity: switch.amplifier
            tap_action:
              action: toggle
```

## Development

Requires Flutter 3.50+ (Dart ^3.14).

```bash
flutter pub get
flutter analyze
flutter test                          # all tests
flutter test test/dashboard           # one folder
flutter test --plain-name "sections"  # tests by name
flutter run -d macos                  # or ios / android / windows / linux
```

Platform prerequisites:

- **macOS signing**: the Runner target is signed with an "Apple Development" certificate (`DEVELOPMENT_TEAM` in `macos/Runner.xcodeproj`; change it to your own team in Xcode → Runner → Signing & Capabilities). Ad-hoc signing would change the app's code identity on every build, and macOS would then ask for the login password at each start to unlock the keychain items. After switching the identity once, macOS asks to allow access to the app's existing data and keychain items: allow it (keychain: **Always Allow**).

- **iOS**: deployment target 15.0 or later.
- **Linux**: libsecret for secure storage, e.g. `sudo apt install libsecret-1-0 libsecret-1-dev` (Debian/Ubuntu) or `sudo dnf install libsecret libsecret-devel` (Fedora). A running Secret Service (GNOME Keyring, KWallet) is needed at runtime, and a running `avahi-daemon` for server discovery.
- **Android**: API 23 or later.

The icon name map `lib/features/remotes/mdi_icon_map.g.dart` is generated with `python3 tool/generate_mdi_icon_map.py`. Keep its MDI version equal to the font version of the `flutter_mdi_icons` package.

Planning documents (proposal, specs, design, tasks) live in `openspec/changes/ha-dashboard-remote-control/`.
