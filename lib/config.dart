/// The server, fixed when the app is built: `--dart-define=API_URL=https://...`. The default is the test server.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://portal.dev.aarogyaaniparyavaran.org');

/// Shown in the app, so that nobody takes the test app for the real one.
const testServer = apiUrl != 'https://portal.aarogyaaniparyavaran.org';
