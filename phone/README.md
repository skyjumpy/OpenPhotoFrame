# Send to frame

An Android app that adds Open Photo Frame to the share menu of a phone. Shared
photos and videos are sent to the frame over the home network. Before that they
can be moved, made to fill the screen, or get a comment. The app also shows the
20 photos that arrived last on the frame, to change the same things afterwards.

## Connecting

The app has no address book of frames. On the frame, "Add photos" shows a QR
code. The page behind it installs the app and opens a link of the form
`sendtoframe://connect?address=…&port=…&key=…`. From then on the frame listens on
port 8973 for phones that know the key, see `PhoneAppReceiver` in the frame app.
The app finds a frame again when its address changes, by asking all addresses of
the home network. It sends the key only to a device that has proven to know it.

## How it works

- `lib/share_screen.dart` copies what is shared into the app, because access to
  it ends with the share.
- `lib/outbox.dart` keeps everything that has to be sent in files.
- `SendJobService.kt` runs `sendInBackground` from `lib/main.dart` as a job of
  Android, so that sending continues when the app is closed, and is tried again
  while the frame can't be reached.
- `lib/photo_layout.dart` has the same rules as the frame app for how a photo is
  placed. `test/phone_app_test.dart` of the frame app checks that, and tests both
  sides of the connection together.

Android removes the location from shared photos unless the app has the
permission to see it, so the app asks for that. Photos are sent unchanged.
