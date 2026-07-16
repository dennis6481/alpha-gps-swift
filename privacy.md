# Privacy Policy

Last updated: 2026-07-16

This policy applies to the Alpha GPS iOS app built from this repository.

## What Alpha GPS processes

Alpha GPS processes data locally on the iPhone to provide Bluetooth geotagging for a connected Sony camera:

- **Location.** The app receives the iPhone's current location from Core Location, keeps the latest fix in memory, and encodes latitude, longitude, and time into a location packet for the connected camera. The app does not store a location history.
- **Bluetooth camera information.** The app scans for Sony cameras and communicates with a selected camera over Bluetooth. It stores the camera's Core Bluetooth identifier, display name, enabled settings, remote-control preference, and learned Sony service UUIDs in the app's local preferences so it can recognize saved cameras.
- **Local diagnostic logs.** The app stores up to 500 recent diagnostic log lines in its application-support directory. These can include camera names or identifiers, Bluetooth state, connection events, and transfer results. Logs remain on the device and can be cleared in the app.

## Where data goes

Alpha GPS has no app server, account system, analytics SDK, advertising SDK, crash-reporting SDK, or other network service in the current codebase. It does not upload the data above to the project maintainer or to a third party.

When a camera is connected and ready for transfer, the app sends the current location packet directly to that camera over Bluetooth. The camera is the only intended recipient of that packet.

## Bluetooth and background location

Bluetooth is used to discover, connect to, and exchange geotagging data with a Sony camera. The app declares the `bluetooth-central` background mode so iOS can restore or deliver relevant Bluetooth events.

The app requests location access only when a camera session is ready to transfer location. It declares the `location` background mode so iOS can continue an eligible transfer while the app is backgrounded. Location updates stop when no camera session is ready, and background execution remains subject to iOS scheduling and permission decisions. Background location is not used to keep the app running when no camera transfer is active.

## Your choices

- Disable the app or an individual camera in the app to stop automatic connection and location transfer.
- Forget a camera to remove its app-local camera record. Bluetooth pairings managed by iOS may also need to be removed in iPhone Settings or on the camera.
- Clear diagnostic logs from the **Logs** screen.
- Revoke Bluetooth or location permissions in iOS Settings, or uninstall the app, to stop further processing by the app.

## Changes and questions

Changes to this policy are made in this repository. For questions or corrections, open an issue in this repository.
