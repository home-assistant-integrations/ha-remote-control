## ADDED Requirements

### Requirement: Login with user name and password
The app SHALL obtain Home Assistant tokens by running the HA login flow with the stored user name and password (`POST /auth/login_flow`, `POST /auth/login_flow/{flow_id}`, then `POST /auth/token` with `grant_type=authorization_code`). The resulting access token, refresh token and access-token expiry SHALL be stored in secure storage.

#### Scenario: Successful login
- **WHEN** the login flow is run with valid credentials
- **THEN** the app receives an access token and refresh token and stores both in secure storage

#### Scenario: Invalid credentials
- **WHEN** the login flow step returns an `invalid_auth` error
- **THEN** authentication fails with an "invalid credentials" error and no tokens are stored

#### Scenario: Unsupported login step
- **WHEN** the login flow asks for an additional step (e.g. multi-factor code) instead of returning a result
- **THEN** authentication fails with an error stating that multi-factor authentication is not supported

### Requirement: Token refresh
Before an API call, the app SHALL refresh the access token with `grant_type=refresh_token` when it is expired or expires within 60 seconds. Concurrent callers SHALL share a single in-flight refresh.

#### Scenario: Expired access token
- **WHEN** an API call is about to be made and the access token has expired
- **THEN** the app refreshes the token first and uses the new token for the call

#### Scenario: Concurrent refresh
- **WHEN** two API calls need a refresh at the same time
- **THEN** only one refresh request is sent to Home Assistant

### Requirement: Re-login after refresh failure
If the refresh token is rejected, the app SHALL run the login flow again with the stored credentials. If that also fails with invalid credentials, the app SHALL send the user to the settings screen with an error so they can update the credentials.

#### Scenario: Refresh token revoked
- **WHEN** a refresh request is rejected and the stored credentials are still valid
- **THEN** the app logs in again silently and continues the original request

#### Scenario: Password changed on server
- **WHEN** both refresh and re-login fail with invalid credentials
- **THEN** the user is shown the settings screen with an "invalid user name or password" error

### Requirement: Authenticated WebSocket session
The app SHALL open a WebSocket to `/api/websocket`, answer the `auth_required` message with the current access token, and treat `auth_invalid` as an expired token (refresh, then reconnect once).

#### Scenario: WebSocket auth succeeds
- **WHEN** the server sends `auth_required` and the app replies with a valid token
- **THEN** the server responds `auth_ok` and the session is ready for commands

#### Scenario: WebSocket auth rejected
- **WHEN** the server responds `auth_invalid`
- **THEN** the app refreshes the token and reconnects once before reporting an authentication error
