/// Configuration and constants for the app
///
/// This file contains all app-wide constants and configuration settings
library;

// App Info
const String appName = 'Latausväylä';
const String appVersion = '1.0.0';
const String appEmail = 'https://github.com/heihal';


// Map & Location
const double defaultZoomLevel = 15.0;
const double defaultLatitude = 60.1699; // Helsinki
const double defaultLongitude = 24.9384;
const double maxSearchRadiusKm = 100.0;
const double defaultSearchRadiusKm = 50.0;

// Charging Station
const int defaultFastChargerMinPowerKw = 50;
const List<String> plugTypes = [
  'Type 2',
  'CCS',
  'CHAdeMO',
  'Type 1',
  'Type 3A',
];

// API
const String fintrafficApiBaseUrl = 'https://api.fintraffic.fi/charging/v1';


// EV Specifications
const double averageEvRangeKm = 400;
const double averageConsumptionKwh = 0.20; // kWh per km

// Feature Flags
const bool useRealApi = false; // Set to true when API integration is ready
const bool enablePriceAlerts = true;
const bool enableOfflineMode = true;

// Thresholds
const double expensiveChargerThreshold = 0.40; // €/kWh
const double cheapChargerThreshold = 0.30; // €/kWh
