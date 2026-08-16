import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

const bool kGoogleMapsEnabled = bool.fromEnvironment(
  'GOOGLE_MAPS_ENABLED',
  defaultValue: false,
);

class DestinationSelection {
  final String label;
  final LatLng? location;

  const DestinationSelection({required this.label, this.location});
}

class DestinationPickerScreen extends StatefulWidget {
  const DestinationPickerScreen({
    super.key,
    this.initialLocation,
    this.initialLabel,
  });

  final LatLng? initialLocation;
  final String? initialLabel;

  @override
  State<DestinationPickerScreen> createState() =>
      _DestinationPickerScreenState();
}

class _DestinationPickerScreenState extends State<DestinationPickerScreen> {
  static const _defaultLocation = LatLng(20.5937, 78.9629);

  late LatLng _selectedLocation;
  late String _selectedLabel;

  bool get _mapsSupported {
    return kGoogleMapsEnabled &&
        (kIsWeb ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  @override
  void initState() {
    super.initState();
    _selectedLocation = widget.initialLocation ?? _defaultLocation;
    _selectedLabel = widget.initialLabel ?? 'Tap to select a destination';
  }

  void _updateSelection(LatLng location) {
    setState(() {
      _selectedLocation = location;
      _selectedLabel =
          'Lat: ${location.latitude.toStringAsFixed(4)}, Lng: ${location.longitude.toStringAsFixed(4)}';
    });
  }

  Future<String> _resolveSelectedLabel() async {
    if (!_mapsSupported) return _selectedLabel;

    try {
      final placemarks = await placemarkFromCoordinates(
        _selectedLocation.latitude,
        _selectedLocation.longitude,
      );
      if (placemarks.isEmpty) return _selectedLabel;

      final place = placemarks.first;
      final parts =
          [place.name, place.locality, place.administrativeArea, place.country]
              .whereType<String>()
              .map((part) => part.trim())
              .where((part) => part.isNotEmpty && part != '+')
              .toSet()
              .toList();

      return parts.isEmpty ? _selectedLabel : parts.join(', ');
    } catch (_) {
      return _selectedLabel;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pick Destination')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _mapsSupported
                      ? 'Select your trip destination on the map.'
                      : 'Maps are not available on this platform. Enter a destination manually.',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _selectedLabel,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (_mapsSupported)
            Expanded(
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: _selectedLocation,
                  zoom: 5,
                ),
                mapType: MapType.normal,
                onTap: _updateSelection,
                markers: {
                  Marker(
                    markerId: const MarkerId('destination_marker'),
                    position: _selectedLocation,
                  ),
                },
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
              ),
            )
          else
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (value) {
                    setState(() {
                      _selectedLabel = value.trim().isEmpty
                          ? 'Tap to select a destination'
                          : value;
                    });
                  },
                  decoration: InputDecoration(
                    labelText: _mapsSupported
                        ? 'Destination'
                        : 'Manual Destination',
                    border: const OutlineInputBorder(),
                    helperText: _mapsSupported
                        ? null
                        : 'Google Maps is disabled. Enter location manually.',
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final label = await _resolveSelectedLabel();
                  if (!context.mounted) return;
                  Navigator.pop(
                    context,
                    DestinationSelection(
                      label: label,
                      location: _mapsSupported ? _selectedLocation : null,
                    ),
                  );
                },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Confirm Destination'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
