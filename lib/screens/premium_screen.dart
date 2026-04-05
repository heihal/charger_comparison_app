import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lataus_hinta/providers/subscription_provider.dart';

class PremiumScreen extends StatelessWidget {
  const PremiumScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Latausväylä Pro'),
      ),
      body: Consumer<SubscriptionProvider>(
        builder: (context, provider, child) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (provider.isPremium)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green[100],
                    border: Border.all(color: Colors.green),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green, size: 48),
                      SizedBox(height: 8),
                      Text(
                        'You are a Premium Member!',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue[100],
                    border: Border.all(color: Colors.blue),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.star, color: Colors.blue, size: 48),
                      const SizedBox(height: 8),
                      const Text(
                        'Upgrade to Premium',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Unlock powerful features to save money on every charge',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _showUpgradeDialog(context, provider),
                        child: const Text('Upgrade Now - 0.99€/mo'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 32),
              const Text(
                'Premium Features',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              _buildFeatureCard(
                title: 'One-Tap Send to Car',
                description: 'Send charging locations directly to your vehicle',
                icon: Icons.directions_car,
                isPremium: true,
              ),
              _buildFeatureCard(
                title: 'Cheapest Route Planning',
                description:
                    'Find the cheapest charging stops for long road trips',
                icon: Icons.route,
                isPremium: true,
              ),
              _buildFeatureCard(
                title: 'Price Alerts',
                description: 'Get notified when prices drop at your favorite stations',
                icon: Icons.notifications,
                isPremium: true,
              ),
              _buildFeatureCard(
                title: 'Real-time Availability',
                description: 'See live charger status and availability',
                icon: Icons.live_tv,
                isPremium: false,
              ),
              _buildFeatureCard(
                title: 'Price Comparison',
                description: 'Compare prices across all Finnish operators',
                icon: Icons.compare_arrows,
                isPremium: false,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFeatureCard({
    required String title,
    required String description,
    required IconData icon,
    required bool isPremium,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(description),
        trailing: isPremium
            ? const Icon(Icons.star, color: Colors.orange)
            : const Icon(Icons.check, color: Colors.green),
      ),
    );
  }

  void _showUpgradeDialog(BuildContext context, SubscriptionProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose Your Plan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildPlanOption(
              title: 'Monthly',
              price: '0.99€',
              subtitle: 'Renews monthly',
            ),
            const SizedBox(height: 12),
            _buildPlanOption(
              title: 'Yearly',
              price: '8.99€',
              subtitle: 'Best value - 25% off',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              provider.upgradeToPremium();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Upgrade successful!')),
              );
            },
            child: const Text('Upgrade'),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanOption({
    required String title,
    required String price,
    required String subtitle,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(subtitle, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Text(
              price,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
