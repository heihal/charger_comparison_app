import 'package:flutter/material.dart';
import 'package:lataus_hinta/models/user_subscription.dart';
import 'package:lataus_hinta/services/subscription_service.dart';

class SubscriptionProvider extends ChangeNotifier {
  final SubscriptionService _subscriptionService = SubscriptionService();
  
  UserSubscription _subscription = UserSubscription();
  bool _isLoading = false;

  UserSubscription get subscription => _subscription;
  bool get isLoading => _isLoading;
  bool get isPremium => _subscription.isActive;

  Future<void> loadSubscription() async {
    _isLoading = true;
    notifyListeners();

    try {
      _subscription = await _subscriptionService.getUserSubscription();
    } catch (e) {
      print('Error loading subscription: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> upgradeToPremium() async {
    // In production, integrate with payment provider (RevenueCat, Stripe, etc.)
    final expiresAt = DateTime.now().add(Duration(days: 365));
    await _subscriptionService.setPremiumSubscription(
      isPremium: true,
      expiresAt: expiresAt,
    );
    
    _subscription = UserSubscription(
      tier: SubscriptionTier.pro,
      isPremium: true,
      expiresAt: expiresAt,
    );
    
    notifyListeners();
  }

  Future<void> cancelSubscription() async {
    await _subscriptionService.clearSubscription();
    _subscription = UserSubscription();
    notifyListeners();
  }
}
