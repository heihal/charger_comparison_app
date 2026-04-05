import 'package:shared_preferences/shared_preferences.dart';
import 'package:lataus_hinta/models/user_subscription.dart';

class SubscriptionService {
  static const String _premiumKey = 'is_premium';
  static const String _expiresAtKey = 'premium_expires_at';

  Future<UserSubscription> getUserSubscription() async {
    final prefs = await SharedPreferences.getInstance();
    final isPremium = prefs.getBool(_premiumKey) ?? false;
    final expiresAtString = prefs.getString(_expiresAtKey);

    DateTime? expiresAt;
    if (expiresAtString != null) {
      expiresAt = DateTime.parse(expiresAtString);
    }

    return UserSubscription(
      tier: isPremium ? SubscriptionTier.pro : SubscriptionTier.free,
      isPremium: isPremium,
      expiresAt: expiresAt,
    );
  }

  Future<void> setPremiumSubscription({
    required bool isPremium,
    DateTime? expiresAt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_premiumKey, isPremium);
    
    if (expiresAt != null) {
      await prefs.setString(_expiresAtKey, expiresAt.toIso8601String());
    } else {
      await prefs.remove(_expiresAtKey);
    }
  }

  Future<void> clearSubscription() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_premiumKey);
    await prefs.remove(_expiresAtKey);
  }
}
