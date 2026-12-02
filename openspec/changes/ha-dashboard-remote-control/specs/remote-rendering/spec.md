## ADDED Requirements

### Requirement: Platform UI language
All screens of the app (setup, settings, remotes, dialogs and notifications) SHALL use the UI language of the platform the app runs on, built with the `adaptive_platform_ui` package: Cupertino widgets on iOS and macOS, Material 3 widgets on Android, Windows and Linux. Where the package does not provide a widget, or does not render Cupertino for the platform (macOS), the app SHALL use the equivalent Flutter Cupertino or Material 3 widget so that every screen follows one UI language per platform. The app SHALL follow the system light/dark mode on every platform.

#### Scenario: iOS
- **WHEN** the app runs on iOS
- **THEN** app shell, navigation bar, buttons, text fields, alerts and notifications are Cupertino-styled

#### Scenario: macOS
- **WHEN** the app runs on macOS
- **THEN** app shell, navigation bar, buttons, text fields, alerts and notifications are Cupertino-styled, and no Material-styled control is shown

#### Scenario: Android, Windows, Linux
- **WHEN** the app runs on Android, Windows or Linux
- **THEN** app shell, app bar, buttons, text fields, dialogs and snackbars are Material 3-styled

#### Scenario: Dark mode
- **WHEN** the operating system switches to dark mode
- **THEN** the app switches to the dark variant of its platform theme

### Requirement: One page per remote
The remotes screen SHALL show exactly one remote per page. The user SHALL be able to move between remotes by swiping horizontally and by selecting a remote by name from a selector in the app bar. The current remote's name SHALL be visible.

#### Scenario: Swipe to next remote
- **WHEN** the user swipes left on the "TV" remote and "Receiver" is next
- **THEN** the "Receiver" remote is shown

#### Scenario: Select by name
- **WHEN** the user picks "Light" from the remote selector
- **THEN** the "Light" remote is shown

#### Scenario: Desktop navigation
- **WHEN** the app runs on Linux, Windows or macOS
- **THEN** the remote selector is available without swipe gestures and left/right arrow keys switch remotes

### Requirement: Remember last remote
The app SHALL remember the last shown remote and show it again on next launch if it still exists; otherwise it SHALL show the first remote.

#### Scenario: Reopen app
- **WHEN** the user last viewed "Receiver" and restarts the app
- **THEN** the "Receiver" remote is shown first

### Requirement: Render layout and buttons
Each remote SHALL render its layout containers (rows, columns, grids) and buttons as parsed. Buttons SHALL show their MDI icon and name according to the card's `show_icon`/`show_name` options. Unknown icons SHALL fall back to a generic button icon. Buttons SHALL have a touch target of at least 48×48 logical pixels. Buttons with a fixed width/height from the card SHALL use that size (never below 48×48) in a centred row. Headings (Bubble Card separators) SHALL be shown as a label with their icon.

#### Scenario: Icon and name
- **WHEN** a button has icon `mdi:volume-plus` and name "Vol +"
- **THEN** it shows the volume-plus icon and the label "Vol +"

#### Scenario: Hidden name
- **WHEN** a button card sets `show_name: false`
- **THEN** only the icon is shown

#### Scenario: D-pad row
- **WHEN** a row holds Left (64 wide), OK (80 wide) and Right (64 wide) buttons with fixed sizes
- **THEN** the three buttons are shown centred at those sizes, not stretched across the width

#### Scenario: Heading
- **WHEN** a remote contains a separator named "Pro-Ject PreBox DS2" with icon `mdi:amplifier`
- **THEN** that text and icon are shown as a heading above the following buttons

#### Scenario: Unknown icon
- **WHEN** a button's icon name is not in the icon set
- **THEN** a generic fallback icon is shown

### Requirement: Render selectors
A selector SHALL be rendered as a full-width labelled drop-down (Material `DropdownMenu`, or on iOS/macOS a Cupertino row opening an action sheet) with the card's icon in front, showing the current option.

#### Scenario: Selector on macOS
- **WHEN** a remote with an input selector is shown on macOS
- **THEN** the selector shows its label and current option, and tapping it opens an action sheet with all options

### Requirement: Remember window size and position
On macOS, Windows and Linux the app SHALL save the window's size, position and maximized state whenever they change and when the window closes, and SHALL open the window with them on the next start. Saved bounds that are no longer visible on any display SHALL be ignored, and the window SHALL then open at its default size, centred. iOS and Android SHALL be unaffected.

#### Scenario: Restore size and position
- **WHEN** the user resizes the window to 500×900, moves it, quits and starts the app again
- **THEN** the window opens at 500×900 at the same position

#### Scenario: Restore maximized
- **WHEN** the window was maximized when the app quit
- **THEN** the window opens maximized, and un-maximizing returns to the last normal size and position

#### Scenario: Display removed
- **WHEN** the saved position was on a display that is no longer connected
- **THEN** the window opens at its default size, centred on the main display

#### Scenario: First start
- **WHEN** no window bounds are saved
- **THEN** the window opens at its default remote-sized bounds, centred

### Requirement: Adaptive layout
Remotes SHALL be usable on phones in portrait and landscape and on desktop windows. Content wider than the screen SHALL scale down or scroll, never overflow.

#### Scenario: Narrow phone
- **WHEN** a 4-column grid is shown on a 360-pixel-wide screen
- **THEN** all four columns are visible without horizontal overflow

### Requirement: Loading, empty and error states
The remotes screen SHALL show a loading indicator while the dashboard loads, an empty state when no remotes were found, and an error state with a retry action when loading fails.

#### Scenario: No remotes
- **WHEN** the dashboard has no view with supported buttons
- **THEN** an empty state explains that no remotes were found in the dashboard

#### Scenario: Load error
- **WHEN** loading the dashboard fails
- **THEN** an error message and a "Retry" button are shown
