import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:lataus_hinta/providers/charging_provider.dart';
import 'package:lataus_hinta/screens/map_screen.dart';
import 'package:lataus_hinta/utils/app_translations.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = const [
      MapScreen(),
      ListScreen(),
    ];
    _loadInitialData();
  }

  void _loadInitialData() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chargingProvider =
          Provider.of<ChargingProvider>(context, listen: false);

      // Location-based loading is handled by MapScreen.
      // Do not preload Helsinki here, because it masks real browser location.
      if (chargingProvider.stations.isEmpty) {
        chargingProvider.updateFilters(chargingProvider.filterOptions);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.map),
            label: AppTranslations.text(context, 'tab.map'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.list),
            label: AppTranslations.text(context, 'tab.list'),
          ),
        ],
      ),
    );
  }
}

class ListScreen extends StatelessWidget {
  const ListScreen({super.key});

  String _sourceLabel(BuildContext context, String source) {
    switch (source.toLowerCase()) {
      case 'mock':
        return AppTranslations.text(context, 'source.mock');
      case 'open charge map':
        return AppTranslations.text(context, 'source.ocm');
      case 'afir':
      default:
        return AppTranslations.text(context, 'source.afir');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChargingProvider>(
      builder: (context, provider, child) {
        if (provider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (provider.error != null) {
          return Center(
            child: Text('Error: ${provider.error}'),
          );
        }

        final stations = provider.filteredStations;

        return ListView.builder(
          itemCount: stations.length,
          itemBuilder: (context, index) {
            final station = stations[index];
            final distanceMeters = Geolocator.distanceBetween(
              provider.userLatitude,
              provider.userLongitude,
              station.latitude,
              station.longitude,
            );
            return Card(
              margin: const EdgeInsets.all(8),
              child: ListTile(
                leading: Icon(
                  station.available ? Icons.check_circle : Icons.cancel,
                  color: station.available ? Colors.green : Colors.red,
                ),
                title: Text(station.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        Text(station.operator),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          avatar: const Icon(Icons.verified, size: 14),
                          label: Text(
                            '${AppTranslations.text(context, 'station.source')}: ${_sourceLabel(context, station.dataSource)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${station.plugTypes.join(", ")} • ${station.powerKw}kW',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      station.hasAvailabilityData
                          ? '${AppTranslations.text(context, 'station.availability')}: ${station.availableEvses}/${station.totalEvses}'
                          : '${AppTranslations.text(context, 'station.availability')}: ${AppTranslations.text(context, 'station.availabilityUnknown')}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      '${AppTranslations.text(context, 'list.distance')}: ${_formatDistance(distanceMeters)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                trailing: Text(
                  station.hasPrice
                      ? '${station.pricePerKwh.toStringAsFixed(2)}€'
                      : AppTranslations.text(context, 'price.unavailable'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: station.hasPrice ? Colors.blue : Colors.grey.shade700,
                  ),
                ),
                onTap: () {
                  _showStationDetail(context, station);
                },
              ),
            );
          },
        );
      },
    );
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  void _showStationDetail(BuildContext context, dynamic station) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              station.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Chip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: const Icon(Icons.verified, size: 14),
              label: Text(
                '${AppTranslations.text(context, 'station.source')}: ${_sourceLabel(context, station.dataSource)}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 4),
            Text('Operator: ${station.operator}'),
            Text('Address: ${station.address}'),
            Text('Power: ${station.powerKw}kW'),
            Text('Plugs: ${station.plugTypes.join(", ")}'),
            station.hasPrice
                ? Text(
                    'Price: ${station.pricePerKwh.toStringAsFixed(2)}€/kWh',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  )
                : Row(
                    children: [
                      const Icon(Icons.money_off, size: 18, color: Colors.grey),
                      const SizedBox(width: 6),
                      Text(AppTranslations.text(context, 'price.unavailable')),
                    ],
                  ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                // TODO: Implement navigation
                Navigator.pop(context);
              },
              child: const Text('Navigate'),
            ),
          ],
        ),
      ),
    );
  }
}
