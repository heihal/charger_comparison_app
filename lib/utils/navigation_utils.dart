import 'package:url_launcher/url_launcher.dart';

class NavigationUtils {
  /// Open the address in Google Maps/default navigation app
  static Future<void> openNavigation(
    double latitude,
    double longitude,
    String label,
  ) async {
    final gmmIntentUri = Uri(
      scheme: 'geo',
      path: '$latitude,$longitude',
      queryParameters: {
        'q': '$latitude,$longitude($label)',
      },
    );

    if (await canLaunchUrl(gmmIntentUri)) {
      await launchUrl(gmmIntentUri);
    }
  }

  /// Send to car (Tesla example - would need Fleet API key)
  static Future<void> sendToCar(
    double latitude,
    double longitude,
    String stationName,
  ) async {
    // TODO: Implement actual Tesla Fleet API or equivalent
    // For now, fall back to navigation
    await openNavigation(latitude, longitude, stationName);
  }
}
