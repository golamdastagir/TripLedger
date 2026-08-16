import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/utils/confirm_delete.dart';
import 'destination_picker_screen.dart';

class TripSettingsScreen extends StatefulWidget {
  final String tripId;

  const TripSettingsScreen({super.key, required this.tripId});

  @override
  State<TripSettingsScreen> createState() => _TripSettingsScreenState();
}

class _TripSettingsScreenState extends State<TripSettingsScreen> {
  final _nameController = TextEditingController();
  final _budgetController = TextEditingController();
  final _descriptionController = TextEditingController();

  DateTime? _startDate;
  DateTime? _endDate;
  String _destinationLabel = '';
  LatLng? _destinationLatLng;
  bool _loaded = false;
  bool _isSaving = false;

  DocumentReference<Map<String, dynamic>> get _tripRef =>
      FirebaseFirestore.instance.collection('trips').doc(widget.tripId);

  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _load(Map<String, dynamic> data) {
    if (_loaded) return;
    _loaded = true;
    _nameController.text = data['name'] as String? ?? '';
    _budgetController.text = ((data['budget'] ?? 0).toDouble()).toString();
    _descriptionController.text = data['description'] as String? ?? '';
    _destinationLabel = data['destination'] as String? ?? '';
    final latitude = (data['destinationLatitude'] as num?)?.toDouble();
    final longitude = (data['destinationLongitude'] as num?)?.toDouble();
    if (latitude != null && longitude != null) {
      _destinationLatLng = LatLng(latitude, longitude);
    }
    _startDate = (data['startDate'] as Timestamp?)?.toDate();
    _endDate = (data['endDate'] as Timestamp?)?.toDate();
  }

  Future<DestinationSelection?> _showDestinationSearchDialog() async {
    final controller = TextEditingController(text: _destinationLabel);
    final query = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Search destination'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Destination',
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (value) => Navigator.pop(context, value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Search'),
            ),
          ],
        );
      },
    );

    if (query == null || query.trim().isEmpty || !mounted) return null;

    try {
      final locations = <Location>[];
      final seenCoordinates = <String>{};
      for (final searchQuery in _destinationSearchQueries(query.trim())) {
        final List<Location> matches;
        try {
          matches = await locationFromAddress(searchQuery);
        } catch (_) {
          continue;
        }
        for (final location in matches) {
          final key =
              '${location.latitude.toStringAsFixed(5)},${location.longitude.toStringAsFixed(5)}';
          if (seenCoordinates.add(key)) {
            locations.add(location);
          }
        }
      }
      if (!mounted) return null;

      if (locations.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No matching locations found.')),
        );
        return _showManualDestinationDialog(initialLabel: query.trim());
      }

      final options = <DestinationSelection>[];
      final seen = <String>{};
      for (final location in locations.take(6)) {
        final label = await _resolveDestinationName(
          fallback: query.trim(),
          latitude: location.latitude,
          longitude: location.longitude,
        );
        if (!seen.add(label.toLowerCase())) continue;
        options.add(
          DestinationSelection(
            label: label,
            location: LatLng(location.latitude, location.longitude),
          ),
        );
      }
      if (!mounted) return null;

      final selected = await showModalBottomSheet<DestinationSelection>(
        context: context,
        showDragHandle: true,
        builder: (context) {
          return SafeArea(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(12),
              itemCount: options.length + 1,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                if (index == options.length) {
                  return ListTile(
                    leading: const Icon(Icons.edit_location_alt_outlined),
                    title: const Text('Set destination manually'),
                    subtitle: const Text('Edit name and optional coordinates'),
                    onTap: () => Navigator.pop(
                      context,
                      const DestinationSelection(label: '__manual__'),
                    ),
                  );
                }

                final option = options[index];
                return ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(option.label),
                  subtitle: const Text('Tap to select this destination'),
                  onTap: () => Navigator.pop(context, option),
                );
              },
            ),
          );
        },
      );

      if (selected?.label == '__manual__') {
        return _showManualDestinationDialog(initialLabel: query.trim());
      }
      return selected;
    } catch (error) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Destination search failed: $error')),
      );
      return _showManualDestinationDialog(initialLabel: query.trim());
    }
  }

  Future<String> _resolveDestinationName({
    required String fallback,
    required double latitude,
    required double longitude,
  }) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isEmpty) return fallback;

      final place = placemarks.first;
      final name = (place.name ?? '').trim();
      final parts =
          [
                if (!_looksLikeStreetAddress(name)) name,
                place.locality,
                place.subAdministrativeArea,
                place.administrativeArea,
                place.country,
              ]
              .whereType<String>()
              .map((part) => part.trim())
              .where((part) => part.isNotEmpty && part != '+')
              .toSet()
              .toList();

      return parts.isEmpty ? fallback : parts.join(', ');
    } catch (_) {
      return fallback;
    }
  }

  bool _looksLikeStreetAddress(String value) {
    final lower = value.toLowerCase();
    return RegExp(r'\d').hasMatch(value) ||
        lower.contains('house') ||
        lower.contains('road') ||
        lower.contains('street') ||
        lower.contains('#');
  }

  List<String> _destinationSearchQueries(String query) {
    final trimmed = query.trim();
    final lower = trimmed.toLowerCase();
    return [
      trimmed,
      if (!lower.contains('district')) '$trimmed district',
      if (!lower.contains('city')) '$trimmed city',
      if (!lower.contains('division')) '$trimmed division',
    ];
  }

  Future<DestinationSelection?> _showManualDestinationDialog({
    String? initialLabel,
    LatLng? initialLocation,
  }) async {
    final nameController = TextEditingController(
      text: initialLabel ?? _destinationLabel,
    );
    final latitudeController = TextEditingController(
      text: initialLocation?.latitude.toString() ?? '',
    );
    final longitudeController = TextEditingController(
      text: initialLocation?.longitude.toString() ?? '',
    );

    final result = await showDialog<DestinationSelection>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Set destination manually'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Display name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: latitudeController,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Latitude (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: longitudeController,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Longitude (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final label = nameController.text.trim();
                if (label.isEmpty) return;

                final latitude = double.tryParse(
                  latitudeController.text.trim(),
                );
                final longitude = double.tryParse(
                  longitudeController.text.trim(),
                );

                Navigator.pop(
                  context,
                  DestinationSelection(
                    label: label,
                    location: latitude != null && longitude != null
                        ? LatLng(latitude, longitude)
                        : null,
                  ),
                );
              },
              child: const Text('Use Destination'),
            ),
          ],
        );
      },
    );

    nameController.dispose();
    latitudeController.dispose();
    longitudeController.dispose();
    return result;
  }

  Future<void> _chooseDestination() async {
    final result = await _showDestinationSearchDialog();
    if (result == null || result.label.isEmpty || !mounted) return;

    setState(() {
      _destinationLabel = result.label;
      _destinationLatLng = result.location;
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initialDate = (isStart ? _startDate : _endDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: initialDate,
    );

    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
    });

    try {
      await _tripRef.update({
        'name': _nameController.text.trim(),
        'budget': double.tryParse(_budgetController.text.trim()) ?? 0,
        'description': _descriptionController.text.trim(),
        'destination': _destinationLabel.isNotEmpty
            ? _destinationLabel
            : 'Destination not set',
        'destinationLatitude':
            _destinationLatLng?.latitude ?? FieldValue.delete(),
        'destinationLongitude':
            _destinationLatLng?.longitude ?? FieldValue.delete(),
        if (_startDate != null) 'startDate': Timestamp.fromDate(_startDate!),
        if (_endDate != null) 'endDate': Timestamp.fromDate(_endDate!),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Trip settings saved.')));
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _confirmDelete() async {
    final shouldDelete = await confirmDelete(context);
    if (!shouldDelete) return;
    await _deleteTrip();
  }

  Future<void> _deleteTrip() async {
    final batch = FirebaseFirestore.instance.batch();

    final memberSnapshot = await _tripRef.collection('members').get();
    for (final memberDoc in memberSnapshot.docs) {
      batch.delete(memberDoc.reference);
    }

    final ledgerSnapshot = await _tripRef.collection('ledger').get();
    for (final ledgerDoc in ledgerSnapshot.docs) {
      batch.delete(ledgerDoc.reference);
    }

    final invitationSnapshot = await _tripRef.collection('invitations').get();
    for (final invitationDoc in invitationSnapshot.docs) {
      batch.delete(invitationDoc.reference);
    }

    batch.delete(_tripRef);
    await batch.commit();

    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trip Settings')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _tripRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data?.data();
          if (data == null) {
            return const Center(child: Text('Trip not found.'));
          }

          _load(data);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Trip name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _budgetController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Budget',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _chooseDestination,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.place_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Destination',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _destinationLabel.isEmpty
                                  ? 'Search and select a map location'
                                  : _destinationLabel,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_right),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: true),
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        _startDate == null
                            ? 'Start date'
                            : '${_startDate!.day}/${_startDate!.month}/${_startDate!.year}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: false),
                      icon: const Icon(Icons.event),
                      label: Text(
                        _endDate == null
                            ? 'End date'
                            : '${_endDate!.day}/${_endDate!.month}/${_endDate!.year}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isSaving ? null : _save,
                child: Text(_isSaving ? 'Saving...' : 'Save Settings'),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _confirmDelete,
                icon: const Icon(Icons.delete),
                label: const Text('Delete Trip'),
              ),
            ],
          );
        },
      ),
    );
  }
}
