## ADDED Requirements

### Requirement: Execute button action
When the user presses an enabled button, the app SHALL ask Home Assistant to perform the button's action through the WebSocket `call_service` command, using the button's domain, service, data and target unchanged. A `toggle` button SHALL call `homeassistant.toggle` with the card's entity as target.

#### Scenario: Send remote command
- **WHEN** the user presses a button configured with `remote.send_command`, target `remote.tv` and data `{command: volume_up}`
- **THEN** the app sends `call_service` with domain `remote`, service `send_command`, target `{entity_id: remote.tv}` and service data `{command: volume_up}`

#### Scenario: Toggle button
- **WHEN** the user presses a `toggle` button for `switch.amp`
- **THEN** the app calls `homeassistant.toggle` with target `{entity_id: switch.amp}`

#### Scenario: Disabled button
- **WHEN** the user presses a disabled button
- **THEN** no request is sent

### Requirement: Press feedback
Each press SHALL give immediate visual feedback and, on mobile platforms, haptic feedback. A failed call SHALL show a short, non-blocking, platform-styled error notification (snackbar or toast) naming the button and the reason.

#### Scenario: Successful press
- **WHEN** Home Assistant confirms the service call
- **THEN** the button shows its pressed state and no error is shown

#### Scenario: Service error
- **WHEN** Home Assistant returns an error (e.g. entity not found)
- **THEN** a non-blocking message such as "Vol +: entity remote.tv not found" is shown

### Requirement: Low-latency command path
Button presses SHALL reuse the open authenticated WebSocket. Presses SHALL be sent in the order they were made. If the connection dropped, the app SHALL reconnect and send the press once; presses SHALL NOT be retried after a server-side error.

#### Scenario: Rapid presses
- **WHEN** the user presses "Vol +" five times quickly
- **THEN** five `call_service` requests are sent in order over the same connection

#### Scenario: Connection lost
- **WHEN** the WebSocket is closed at the time of a press
- **THEN** the app reconnects, authenticates and sends the press once

#### Scenario: Server unreachable
- **WHEN** reconnecting fails
- **THEN** the press is dropped and a "server unreachable" message is shown

### Requirement: Long-press action
A button whose `hold_action` is supported and differs from its `tap_action` SHALL send the hold action once when pressed for at least 500 ms, instead of the tap action.

#### Scenario: Long-press back
- **WHEN** the user holds a "Back" button whose hold action is `button.press` on `button.apple_tv_back_long_press`
- **THEN** only the long-press action is sent, once

#### Scenario: Hold action none
- **WHEN** a button has `hold_action: {action: none}` and the user holds it
- **THEN** the tap action is sent once when released, as for a tap

### Requirement: Hold to repeat
A button whose card has a `hold_action` identical to its `tap_action` SHALL repeat its action while held, at most every 250 ms, starting after 500 ms.

#### Scenario: Hold volume up
- **WHEN** the user holds a repeat-enabled "Vol +" button for 1.5 seconds
- **THEN** the action is sent once on press and then repeatedly while held, stopping on release

### Requirement: Choose an option
Choosing an option in a selector SHALL call `<domain>.select_option` (`select` or `input_select`) with `option` set to the chosen value and the selector's entity as target. The selector SHALL show the chosen option at once; if the call fails, it SHALL return to the previous option and the error SHALL be shown like a failed press.

#### Scenario: Choose input
- **WHEN** the user picks `Optical` in the selector for `select.dmp_input`
- **THEN** the app calls `select.select_option` with `{option: Optical}` targeting `select.dmp_input`

#### Scenario: Choice fails
- **WHEN** the service call for the chosen option fails
- **THEN** the selector shows the previous option again and an error message is shown
