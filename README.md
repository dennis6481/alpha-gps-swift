# Alpha GPS

## What is it?

Alpha GPS transfers location data from an iPhone to compatible Sony cameras for live geotagging.

This project is an iOS adaptation of [Saschl/alpha-gps](https://github.com/Saschl/alpha-gps). It has been extensively rewritten in Swift with a native iOS architecture, user interface, and platform-specific implementation.

This project is independently maintained and is not affiliated with or officially endorsed by the original project or its author. It is also not an official Sony app.

The Swift implementation retains the project's geotagging purpose and protocol knowledge. The original project credits [sony_camera_bluetooth_external_gps](https://github.com/anoulis/sony_camera_bluetooth_external_gps) for Bluetooth protocol research and [AlphaSync](https://github.com/mlapaglia/AlphaSync) for compatibility insights for cameras that use Sony Creators' App rather than Imaging Edge.

## How to install?

Out of respect for the original project's copyright and attribution, this independently maintained Swift rewrite will not be distributed through the App Store. Clone this repository and build it locally with Xcode instead. The original author's Alpha GPS app remains available on the [App Store](https://apps.apple.com/us/app/alpha-gps-geotagging/id6760982303).

1. Clone the repository:

   ```bash
   git clone git@github.com:dennis6481/alpha-gps-swift.git
   cd alpha-gps-swift
   ```

2. Open [alphagps.xcodeproj](alphagps.xcodeproj) in Xcode.
3. Select the `alphagps` target and choose your Development Team under **Signing & Capabilities**.
4. If Xcode cannot provision the default Bundle Identifier for your team, use a unique identifier for the app target.
5. Connect an iPhone, select it as the run destination, then build and run.
6. Grant Bluetooth access when requested. For background geotagging, grant location access and enable **Precise Location**; iOS may require **Always** location access for background operation.

The project deployment target is iOS 18.0. A simulator can be used to inspect the interface, but a physical iPhone and a compatible camera are required to test Bluetooth discovery, pairing, camera transfer, background behavior, and real location updates.

## How can I contribute?

As the project is open source, contributions are welcome. Check out the repository, open `alphagps.xcodeproj`, and create a Pull Request.


## How does it work?

### Associate the device

- Enable Bluetooth-based location linking on the camera, turn on Bluetooth on the iPhone, and grant the requested permissions.
- Complete onboarding, then place the camera in pairing mode if it has not been paired before.
- Select the camera from **Nearby Cameras**. Once the connection and camera handshake complete, it is saved and location transfer begins.
- Alpha GPS uses Core Location's system-supported background location mechanisms. It starts location access after a camera connection has completed the GPS transfer handshake. When iOS allows background location delivery, the system location indicator is the user-visible signal that location access is active.
- Alpha GPS no longer uses a custom Live Activity or Dynamic Island status display. Those surfaces can outlive the app process and are not a reliable signal that the app is still running or that the camera is receiving location.
- The meaningful transfer status is the camera connection and the app's recent Bluetooth write result. Use the camera status and in-app Logs screen to confirm that location packets are reaching the camera.
- When the camera turns off or is unavailable, active transfer stops and the app releases the active connection resources. iOS controls when background work can run. If the user force quits the app, iOS does not guarantee continued background execution; reopen Alpha GPS to resume service.
- Review the in-app **Logs** screen when troubleshooting. Logs remain on the device; include only relevant, reviewed details when opening an issue.

## It doesn't work!

For troubleshooting you can try the following steps.

- Turn off the camera - wait one minute - turn it on again
- Remove the saved camera and try again (swipe left on a saved camera, tap **Delete**, then confirm)
- Confirm that Bluetooth and location permissions are still granted in iOS Settings
- Confirm that Precise Location is enabled if geotag accuracy seems off

### Still no luck?

- Open an issue in this repository with the camera model, iOS version, and relevant reviewed log lines.

## Which cameras are supported?

- Cameras need to expose Sony's Bluetooth location-linking protocol. Compatibility varies by model and configuration, and this project does not claim exhaustive model coverage. Please report successful and unsuccessful camera models.

## Privacy

Alpha GPS processes location only to send it directly to the connected camera over Bluetooth. It has no app server, analytics SDK, advertising SDK, or crash-reporting SDK. See [privacy.md](privacy.md) for the data processed and stored locally, as well as the purpose of Bluetooth and background location access.

## License

This repository is distributed under the [GNU General Public License v3.0](LICENSE). The original project and other contributors retain rights in their respective work; keep applicable notices and make GPL-covered source available when distributing modified versions.
