<a href="https://hosted.weblate.org/engage/alpha-gps/">
<img src="https://hosted.weblate.org/widget/alpha-gps/svg-badge.svg" alt="Übersetzungsstatus" />
</a>


## What is it?

App for transmitting location data to Sony cameras. I was fed up with the official app and found a python script (https://github.com/anoulis/sony_camera_bluetooth_external_gps) that got the protocol right, so I thought let's make a better app.

Also big thanks to https://github.com/mlapaglia/AlphaSync which provided insights into how to enable the functionality for devices that use the Sony creators's app instead of Imaging Edge.

The current repository targets iOS only. It pairs with supported Sony cameras and transfers GPS coordinates from your iPhone to the camera for live geotagging.

> [!NOTE]
> I will move and add documentation to the new webpage at https://alphagps.app in the future


## How to install?


<a href="https://apps.apple.com/us/app/alpha-gps-geotagging/id6760982303"><img width="200" alt="Download_on_the_App_Store_Badge_US" src="Download_on_the_App_Store_Badge_US-UK_RGB_blk_092917.svg"/></a>
  

## How can I contribute?
As the project is open source, contributions are welcome. Check out the repo, open the iOS project, and create a Pull Request.
If you wish to improve the translations, the project is also available on Weblate. Check it out [here](https://hosted.weblate.org/engage/alpha-gps/)

If you want to contribute financially, consider supporting my work via [Buy Me A Coffee](https://buymeacoffee.com/wj8tism4dq)

<a href="https://buymeacoffee.com/wj8tism4dq"><img width="244" height="54" alt="bmc-brand-logo" src="https://github.com/user-attachments/assets/59ffdcd5-d287-479f-b067-d97b67519691" /></a>


## How does it work?

### Associate the device
- Make sure you grant the app the needed permissions. Background location is important so that the app runs properly when the phone is not in use.
- Select Start and follow the instructions. Make sure Bluetooth is turned on and the camera is in coupling mode (if it was not coupled before already, then this step is not necessary). The app should prompt you to bond the device if needed.
- After selecting the device, it should appear on the list of associated devices and will start transmitting the location data.
- When turning off the camera, the transmission will stop and the app will release any active connection resources.
- Check the logs if any issues are found and post them here.

## It doesn't work!

For troubleshooting you can try the following steps.

- Turn off the camera - wait one minute - turn it on again
- Remove the association and try again (tap on the device on the main screen to get to this option)
- Confirm that Bluetooth and location permissions are still granted in iOS Settings
- Confirm that Precise Location is enabled if geotag accuracy seems off

### Still no luck?
- Feel free to open an issue here on Github and paste the logs if possible (accessible from the main screen by clicking on the icon with the three lines). I will take a look then

## Which cameras are supported?

- All cameras that are supported by the Imaging Edge and Creators' app should also be supported. Reports are welcome, as I do not own all cameras ;) A6400 and ZV-E10 are confirmed working.


<img width="242" height="512" alt="unnamed (1)" src="https://github.com/user-attachments/assets/0ee0e403-70a1-431c-bb68-99ddf03b95c3" />

<img width="242" height="512" alt="unnamed (3)" src="https://github.com/user-attachments/assets/7acf30f5-3bbd-4d66-a5c0-bd779c47ccc8" />
<img width="242" height="512" alt="unnamed (4)" src="https://github.com/user-attachments/assets/60c69256-10be-4422-8864-525b146d174f" />
