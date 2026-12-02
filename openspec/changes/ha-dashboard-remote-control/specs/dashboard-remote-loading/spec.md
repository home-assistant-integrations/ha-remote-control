## ADDED Requirements

### Requirement: Resolve dashboard by name
The app SHALL resolve the entered dashboard name to a Lovelace dashboard. It SHALL match, case-insensitively, first against dashboard URL paths and then against dashboard titles. The value `default` or `lovelace` SHALL resolve to the default dashboard.

#### Scenario: Match by URL path
- **WHEN** the user entered `dashboard-remotes` and a dashboard with that URL path exists
- **THEN** that dashboard is used

#### Scenario: Match by title
- **WHEN** the user entered `Remotes` and a dashboard titled "Remotes" exists
- **THEN** that dashboard is used

#### Scenario: No match
- **WHEN** no dashboard matches the entered name
- **THEN** loading fails with a "dashboard not found" error

### Requirement: Fetch dashboard configuration
The app SHALL fetch the dashboard configuration through the WebSocket command `lovelace/config` with the resolved `url_path`.

#### Scenario: Configuration loaded
- **WHEN** the dashboard is resolved
- **THEN** the app requests `lovelace/config` and receives the dashboard's views

#### Scenario: Dashboard in auto-generated mode
- **WHEN** Home Assistant returns `config_not_found` (dashboard not yet taken over)
- **THEN** loading fails with an error explaining that the dashboard has no stored configuration

### Requirement: One remote per view
Each view in the dashboard SHALL become one remote, in view order. The remote's name SHALL be the view title, falling back to its path, then "Remote N". Views marked as hidden (`visible: false`) SHALL be skipped. Views with no supported buttons SHALL be skipped.

#### Scenario: Three views
- **WHEN** the dashboard has views "TV", "Receiver" and "Light"
- **THEN** three remotes named "TV", "Receiver" and "Light" are created in that order

#### Scenario: View without title
- **WHEN** a view has no title but path `tv`
- **THEN** the remote is named "tv"

#### Scenario: View without buttons
- **WHEN** a view contains only unsupported cards
- **THEN** no remote is created for that view

### Requirement: Supported cards and layout
The parser SHALL support `button` cards as buttons and `horizontal-stack`, `vertical-stack` and `grid` cards as layout containers (including nesting). It SHALL also support `custom:bubble-card` cards with `card_type: sub-buttons` (each row of `sub_button.main`/`sub_button.bottom`, or a plain `sub_button` list, becomes a row of buttons; a row whose buttons all set `fill_width: false` keeps their `width`/`custom_height` and is centred), `custom:bubble-card` cards with `card_type: separator` (shown as a heading), `custom:bubble-card` cards with `card_type: media-player` (a centred row of power, previous, next and play/pause keys calling `media_player.toggle`, `media_previous_track`, `media_next_track` and `media_play_pause` on the card's `entity`; each key is left out when its `hide.<name>_button` is true; the volume control is not shown), and `custom:i18n-card` wrappers (the wrapped `card` is parsed after translation). It SHALL read cards from both masonry/panel views (`cards`) and sections views (`sections[].cards`). Any other card (including other Bubble Card types) SHALL be scanned generically: nested objects with a `type` SHALL be parsed as cards; objects with a supported `tap_action` or `hold_action` SHALL become buttons, lists of buttons SHALL become rows (more than five: a grid), and a card's `title` or `heading` SHALL become a heading above its buttons. Cards without supported actions SHALL be ignored without failing the whole remote.

#### Scenario: Grid of buttons
- **WHEN** a view contains a `grid` card with `columns: 3` and nine `button` cards
- **THEN** the remote contains a 3-column grid with nine buttons

#### Scenario: Nested stacks
- **WHEN** a `vertical-stack` contains a `horizontal-stack` of buttons
- **THEN** the remote preserves the row-inside-column layout

#### Scenario: Bubble Card sub-buttons
- **WHEN** a view contains a `custom:bubble-card` with `card_type: sub-buttons` whose `sub_button.bottom` has a row with Left, OK and Right buttons that set `fill_width: false` and `width: 64`
- **THEN** the remote contains a centred row of three 64-wide buttons with their names, icons and actions

#### Scenario: i18n-card wrapper
- **WHEN** a `custom:i18n-card` wraps a sub-buttons card and the device language is German
- **THEN** the wrapped card is parsed and its button names are translated to German

#### Scenario: Media player controls
- **WHEN** a view contains a Bubble Card `media-player` card for `media_player.apple_tv` with `hide: {volume_button: true}`
- **THEN** the remote contains one row with power, previous, next and play/pause keys targeting `media_player.apple_tv`

#### Scenario: Hidden media buttons
- **WHEN** the media-player card sets `hide: {power_button: true, play_pause_button: true}`
- **THEN** the row contains only the previous and next keys

#### Scenario: Other Bubble Card types
- **WHEN** a view contains a Bubble Card `empty-column` card
- **THEN** that card is ignored and the remote's other buttons are kept

#### Scenario: Unknown card with action list
- **WHEN** a view contains a `custom:mushroom-chips-card` whose `chips` are two objects with `tap_action: {action: perform-action, perform_action: remote.send_command}`
- **THEN** the remote contains one row with two buttons sending those commands

#### Scenario: Known card inside unknown wrapper
- **WHEN** a `conditional` card wraps a `horizontal-stack` of `button` cards
- **THEN** the remote contains that row of buttons

#### Scenario: Unknown card with its own action
- **WHEN** a view contains a `tile` card for `switch.tv` with `tap_action: {action: toggle}`
- **THEN** the remote contains a button that toggles `switch.tv`

#### Scenario: Unsupported card
- **WHEN** a view contains a `history-graph` card next to button cards
- **THEN** the history graph is ignored and the buttons are kept

### Requirement: Select cards
A `custom:bubble-card` with `card_type: select` whose `entity` is a `select` or `input_select` entity SHALL become a selector. Its options and current option SHALL come from the entity's state (`attributes.options`, `state`) read while loading. Its label SHALL be the card's `name`, falling back to the entity's friendly name, then the entity id. A selector whose entity state is unknown SHALL be shown disabled. A view whose only controls are selectors SHALL still become a remote.

#### Scenario: Input selector
- **WHEN** a view contains a Bubble Card `select` card for `select.dmp_input` whose state is `USB` with options `USB`, `Optical`, `Coax`
- **THEN** the remote contains a selector for `select.dmp_input` with those three options and `USB` selected

#### Scenario: Unknown entity state
- **WHEN** the select card's entity is missing from the entity states
- **THEN** the selector is shown disabled and the other controls still load

### Requirement: i18n-card translations
Strings of the form `t:<key>` inside a `custom:i18n-card`'s `card` SHALL be translated like the i18n-card does: the language is the device language (e.g. `de-CH`, then `de`, then `en`); keys are looked up in the card's own `translations` for that language, then in the `CATALOGUE` of the i18n-card resource module (read from `lovelace/resources`, as a `data:` URL or a file on the server), then in its `en` entries. A key found nowhere SHALL be shown as readable text (`volume_down` → "Volume down"). A missing or unreadable resource SHALL NOT fail loading.

#### Scenario: Catalogue translation
- **WHEN** the resource catalogue has `de: {volume_up: "Lauter"}` and the device language is `de-CH`
- **THEN** a button named `t:volume_up` is labelled "Lauter"

#### Scenario: Per-card override
- **WHEN** the i18n-card has `translations: {de: {volume_up: "Lautstärke +"}}`
- **THEN** that card's `t:volume_up` button is labelled "Lautstärke +"

#### Scenario: No catalogue
- **WHEN** no i18n-card resource can be read
- **THEN** a button named `t:volume_down` is labelled "Volume down" and the remotes still load

### Requirement: Button model
Each button SHALL carry its display name, its icon (MDI name), its tap action and its hold action. A button's name SHALL fall back to the entity's friendly name, then the entity id. Supported tap actions SHALL be `perform-action` (and legacy `call-service`) with `perform_action`/`service`, `data`/`service_data` and `target`, and `toggle` on the card's entity. A button whose tap action is missing or unsupported (e.g. `navigate`, `url`, `more-info`) SHALL be shown disabled. A `hold_action` is parsed the same way; `action: none` or an unsupported hold action means no hold action. `confirmation` options are ignored.

#### Scenario: Send-command button
- **WHEN** a button card has `tap_action: {action: perform-action, perform_action: remote.send_command, target: {entity_id: remote.tv}, data: {command: volume_up}}`
- **THEN** the button model holds service `remote.send_command`, target `remote.tv` and data `{command: volume_up}`

#### Scenario: Legacy call-service button
- **WHEN** a button card uses `action: call-service` with `service` and `service_data`
- **THEN** it is converted to the same model as an equivalent `perform-action` button

#### Scenario: Navigate button
- **WHEN** a button card has `tap_action: {action: navigate}`
- **THEN** the button is shown disabled

### Requirement: Reload remotes
The user SHALL be able to reload the dashboard (pull-to-refresh or a reload action). The app SHALL also reload when it returns to the foreground after more than 10 minutes in the background.

#### Scenario: Manual reload
- **WHEN** the user triggers reload
- **THEN** the dashboard is fetched again and the remotes are rebuilt, keeping the currently shown remote if it still exists
