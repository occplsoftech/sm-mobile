/// The server, fixed when the app is built: `--dart-define=API_URL=https://...`. The default is the test server.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://portal.dev.aarogyaaniparyavaran.org');

/// Shown in the app, so that nobody takes the test app for the real one.
const testServer = apiUrl != 'https://portal.aarogyaaniparyavaran.org';

/// Where the pictures of the map come from: `--dart-define=MAP_URL=https://...`. OpenStreetMap's own server is for tests and
/// few people; choose a paid one before many phones use the app.
const mapUrl = String.fromEnvironment('MAP_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
