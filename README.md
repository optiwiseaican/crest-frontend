# CREST UI

Touchscreen front end for the CREST multi-sensor pH instrument. It runs as a
full-screen kiosk on the instrument's Raspberry Pi (Linux) and, for
development, on macOS or Windows. It talks to the `crest-backend` FastAPI
service over HTTP and one WebSocket.

## Requirements

- Flutter 3.38 or newer (Dart 3.8+)
- The backend running and reachable (default `http://127.0.0.1:8000`)

## Run

```sh
flutter pub get
flutter run -d macos          # or: -d linux, -d windows
```

The backend address is a build-time setting. To point the app at another
host:

```sh
flutter run -d linux --dart-define=CREST_API_BASE=http://192.168.1.50:8000
flutter build linux --release --dart-define=CREST_API_BASE=http://127.0.0.1:8000
```

The WebSocket URL (`ws://…/ws`) is derived from the same value. On macOS the
app is sandboxed; `macos/Runner/*.entitlements` must keep
`com.apple.security.network.client`, otherwise every request fails with
"Operation not permitted".

## Checks

```sh
flutter analyze
flutter test
```

## Layout

| Path | Contents |
| --- | --- |
| `lib/main.dart` | App root: route guard, activity tracking, session-end handling, on-screen keyboard |
| `lib/config/` | `constants.dart` (backend URL), `app_theme.dart` (colours) |
| `lib/services/` | `api_client.dart` (the only HTTP layer) and one service per backend area |
| `lib/state/device_store.dart` | Live sensor readings, one listenable per sensor |
| `lib/models/` | Null-safe JSON models |
| `lib/utils/` | Session manager, JSON helpers, logger, navigator keys |
| `lib/widgets/` | Sidebar, session header, session and password dialogs |
| `lib/screens/` | The pages |
| `test/` | Unit tests |

## How the pieces fit

**HTTP.** Everything goes through `ApiClient`: it adds the bearer token,
applies a timeout (10 s, 60 s for exports), decodes JSON without throwing and
turns every failure into an `ApiException` whose `userMessage` can be shown
as is. A 401 on an authenticated call ends the session once and returns the
app to the login screen. Screens should not import `package:http` themselves.

**Login and session.** The token and user live in memory only, so restarting
the app always requires a new login; nothing sensitive is written to disk or
to the log. `AuthService.login` starts the `SessionManager` and the
WebSocket; `AuthService.logout` stops both, clears live data and tells the
backend. The countdown is computed from the server's expiry time. Touches and
key presses extend the session silently once less than half of it remains;
with no input a warning appears shortly before the end and then the app
returns to login with an explanation.

**Permissions.** The backend sends the user's permission keys at login.
Use `AuthService.can('export_data')` to decide what to show. This only hides
controls; the backend enforces the same keys.

**Live data.** `WSService.I` is one app-wide connection with automatic
reconnect (1 s doubling to 30 s) and stale-connection detection. Readings
land in `DeviceStore.I`; a widget that shows one sensor should listen to
`DeviceStore.I.sensorListenable(id)` so it rebuilds only for that sensor.

**Logging.** Use `AppLog` instead of `print`. It prints in debug builds only.
Never pass it tokens, passwords or response bodies.
