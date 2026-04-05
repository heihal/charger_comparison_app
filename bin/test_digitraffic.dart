import 'package:http/http.dart' as http;
import 'dart:convert';

void main() async {
  final url = 'https://afir.digitraffic.fi/api/charging-network/v1/locations';
  
  print('🔄 Testing Digitraffic AFIR API...');
  print('URL: $url\n');
  
  try {
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Accept': 'application/json',
        'Accept-Encoding': 'gzip, deflate',
      },
    ).timeout(const Duration(seconds: 15));

    print('📡 Response status: ${response.statusCode}');
    print('📡 Response length: ${response.body.length} bytes');
    print('📡 Content-Type: ${response.headers['content-type']}');
    
    if (response.statusCode == 200) {
      // Try to parse as JSON
      try {
        final Map<String, dynamic> geojson = jsonDecode(response.body);
        final List<dynamic> features = geojson['features'] ?? [];
        
        print('\n✅ Successfully parsed GeoJSON!');
        print('📍 Total features: ${features.length}');
        
        if (features.isNotEmpty) {
          final firstFeature = features[0] as Map<String, dynamic>;
          print('\n📌 First feature structure:');
          print('  - Type: ${firstFeature['type']}');
          print('  - Geometry type: ${firstFeature['geometry']?['type']}');
          print('  - Properties keys: ${(firstFeature['properties'] as Map?)?.keys.toList()}');
          
          final props = firstFeature['properties'] as Map<String, dynamic>?;
          if (props != null) {
            print('\n🏢 First station:');
            print('  - ID: ${props['id']}');
            print('  - Name: ${props['name']}');
            print('  - Operator: ${props['operator']}');
            print('  - EVSEs count: ${(props['evses'] as List?)?.length}');
          }
        }
      } catch (e) {
        print('❌ JSON parsing error: $e');
        print('\n📡 Response preview:');
        print(response.body.substring(0, (response.body.length > 500 ? 500 : response.body.length)));
      }
    } else {
      print('❌ HTTP Error ${response.statusCode}');
      print('\nResponse:\n${response.body.substring(0, (response.body.length > 200 ? 200 : response.body.length))}');
    }
  } catch (e) {
    print('❌ Request error: $e');
  }
}
