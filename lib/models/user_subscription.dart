enum SubscriptionTier { free, pro }

class UserSubscription {
  final SubscriptionTier tier;
  final bool isPremium;
  final DateTime? expiresAt;

  UserSubscription({
    this.tier = SubscriptionTier.free,
    this.isPremium = false,
    this.expiresAt,
  });

  bool get hasExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  bool get isActive => isPremium && !hasExpired;
}
