# Smart Maitrin app

Android app (8 and newer) for drivers, Maitrins and cleaners: trips, pad delivery and waste collection by QR code, also without network.
The server, its addresses for the app and the design are in the `school-verification` repository.

    flutter test
    flutter run --dart-define=API_URL=http://10.0.2.2:8080      # emulator and a server on this computer
    flutter build apk --release                                 # test server

The server is fixed at build time; without `API_URL` it is the test server. The map pictures come from OpenStreetMap, which is only for tests and few users; `--dart-define=MAP_URL=https://.../{z}/{x}/{y}.png` sets another server. `lib/data/sync.dart` holds the rules for sending.

The first page shows one job, the next one (`lib/ui/work.dart` decides which). Entries are made one question at a time (`lib/ui/step_page.dart`)
and end on a page that says what was saved and what comes next. Everything else is behind "All".
