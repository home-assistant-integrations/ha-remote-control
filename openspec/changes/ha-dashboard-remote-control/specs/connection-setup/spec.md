## ADDED Requirements

### Requirement: First-run setup
On launch, the app SHALL show a setup screen when no complete configuration (server address, user name, password, dashboard name) is stored. The setup screen SHALL ask for the Home Assistant server (see Server discovery), user name, password and dashboard name. The remotes screen SHALL NOT be reachable until setup has completed successfully.

#### Scenario: First launch
- **WHEN** the app starts and no configuration is stored
- **THEN** the setup screen is shown with the server picker and empty fields for user name, password and dashboard name

#### Scenario: Subsequent launch
- **WHEN** the app starts and a complete configuration is stored
- **THEN** the setup screen is skipped and the app proceeds to load the remotes

#### Scenario: Partial configuration
- **WHEN** the app starts and only some configuration values are stored
- **THEN** the setup screen is shown with the stored values pre-filled

### Requirement: Server discovery
While the setup or settings screen is shown, the app SHALL browse the local network for Home Assistant instances announced via mDNS/zeroconf as `_home-assistant._tcp` and list them in a server drop-down. Each instance SHALL appear once (identified by its TXT `uuid`, else host and port), labelled with its TXT `location_name` and URL. The instance URL SHALL be taken from TXT `internal_url`, else `base_url`, else `http://<host>:<port>`. The drop-down SHALL always offer an "Enter address manually" option that shows the address field. Whenever no server is selected, the first entry SHALL be selected automatically; entries found later SHALL NOT change an existing selection. Browsing SHALL stop when the screen is left.

#### Scenario: Instance discovered
- **WHEN** the setup screen is open with no server selected and an instance announcing `location_name: Home` and `internal_url: http://192.168.1.5:8123` is found
- **THEN** the drop-down lists "Home" with `http://192.168.1.5:8123` and selects it

#### Scenario: Several instances
- **WHEN** two instances are found one after the other
- **THEN** both are listed in discovery order, the first stays selected and the user can pick the other

#### Scenario: Same instance announced twice
- **WHEN** an instance with the same `uuid` is reported again (e.g. on another network interface)
- **THEN** it is listed only once

#### Scenario: Stored server in settings
- **WHEN** the settings screen opens with a stored server URL
- **THEN** the stored server is the first entry and selected, even if it is not discovered

#### Scenario: Nothing found
- **WHEN** no instance is found within 5 seconds
- **THEN** the drop-down shows a "no server found" hint and the manual entry option stays available

#### Scenario: Manual entry
- **WHEN** the user chooses "Enter address manually"
- **THEN** an address field is shown and the Input validation rules apply to it

#### Scenario: Discovery unavailable
- **WHEN** network browsing fails (e.g. no Avahi daemon on Linux, local-network permission denied)
- **THEN** the app shows a hint, offers manual entry and setup still works

### Requirement: Input validation
The setup screen SHALL require a server (a selected discovered instance or a non-empty manual address) and non-empty user name, password and dashboard name before submission. A manually entered server address SHALL accept a bare host name or IP (optionally with port) or a full `http://`/`https://` URL. A bare address without scheme SHALL be normalized to `http://` and, if no port is given, port `8123`.

#### Scenario: Empty field
- **WHEN** the user submits with any field empty
- **THEN** submission is blocked and the empty field is marked with an error message

#### Scenario: Bare host name
- **WHEN** the user enters `homeassistant.local` as manual address
- **THEN** the app uses `http://homeassistant.local:8123` as the server URL

#### Scenario: Full URL
- **WHEN** the user enters `https://ha.example.com`
- **THEN** the app uses `https://ha.example.com` unchanged (default HTTPS port)

#### Scenario: Malformed address
- **WHEN** the user enters an address that cannot be parsed as a host or URL
- **THEN** submission is blocked and the address field shows an error

### Requirement: Connection verification before saving
On submit, the app SHALL verify the configuration by authenticating with the given credentials and loading the given dashboard. The configuration SHALL only be persisted when both succeed. Failures SHALL be reported with a message that distinguishes unreachable server, invalid credentials and dashboard not found.

#### Scenario: Valid configuration
- **WHEN** the server is reachable, credentials are valid and the dashboard exists
- **THEN** the configuration is saved and the remotes screen is shown

#### Scenario: Server unreachable
- **WHEN** the server address cannot be reached
- **THEN** nothing is saved and the user sees a "server unreachable" error

#### Scenario: Invalid credentials
- **WHEN** Home Assistant rejects the user name or password
- **THEN** nothing is saved and the user sees an "invalid user name or password" error

#### Scenario: Unknown dashboard
- **WHEN** authentication succeeds but no dashboard matches the entered name
- **THEN** nothing is saved and the user sees a "dashboard not found" error

### Requirement: Secure credential storage
The user name and password SHALL be stored only in the platform's secure storage (iOS/macOS Keychain, Android Keystore-backed storage, Windows Credential Manager/DPAPI, Linux Secret Service). Credentials and tokens SHALL NOT be written to plain preferences files, logs or crash reports.

#### Scenario: Credentials persisted securely
- **WHEN** setup completes successfully
- **THEN** user name and password are written to secure storage and are absent from any non-secure storage

#### Scenario: No password prompt on every start (macOS)
- **WHEN** the user has allowed the app to access its keychain items once ("Always Allow") and starts a later build of the app
- **THEN** macOS does not ask for the login password again

#### Scenario: Secure storage unavailable
- **WHEN** secure storage cannot be accessed (e.g. no Secret Service on Linux)
- **THEN** the app shows an error explaining that credentials cannot be stored and does not fall back to insecure storage

### Requirement: Plain-HTTP warning
When the selected or entered server URL uses `http://`, the setup screen SHALL warn that the password is sent unencrypted before the user submits.

#### Scenario: HTTP address entered
- **WHEN** the normalized server URL uses `http://`
- **THEN** a visible warning about unencrypted transmission is shown

### Requirement: Edit and reset configuration
The app SHALL provide a settings screen from which the user can edit any configuration value (re-running verification) or sign out. Signing out SHALL delete all stored configuration, credentials and tokens and return to the setup screen.

#### Scenario: Change dashboard
- **WHEN** the user changes the dashboard name in settings and saves
- **THEN** the new dashboard is verified, persisted, and its remotes are loaded

#### Scenario: Sign out
- **WHEN** the user chooses sign out and confirms
- **THEN** all stored values and tokens are removed and the setup screen is shown
