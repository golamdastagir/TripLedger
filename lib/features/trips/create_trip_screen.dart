import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/models/member_model.dart';
import '../../data/models/trip_model.dart';
import '../../state/providers/auth_provider.dart';
import '../../state/providers/trip_provider.dart';
import 'destination_picker_screen.dart';

const bool kGoogleMapsEnabled = bool.fromEnvironment(
  'GOOGLE_MAPS_ENABLED',
  defaultValue: false,
);

class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({super.key});

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  final _formKey = GlobalKey<FormState>();
  final nameCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final budgetCtrl = TextEditingController();
  late TextEditingController memberCtrl;

  final List<String> members = [];
  late Future<List<String>> _memberSuggestionsFuture;
  String destinationLabel = '';
  LatLng? destinationLatLng;

  DateTime startDate = DateTime.now();
  DateTime endDate = DateTime.now().add(const Duration(days: 5));

  String currency = 'USD';
  static const currencyOptions = [
    'USD',
    'EUR',
    'GBP',
    'INR',
    'JPY',
    'AUD',
    'CAD',
    'BDT',
  ];

  void addMember(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (members.contains(trimmed)) return;

    setState(() {
      members.add(trimmed);
      memberCtrl.clear();
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initialDate = isStart ? startDate : endDate;
    final firstDate = isStart ? DateTime.now() : startDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime(2100),
    );

    if (picked == null) return;

    setState(() {
      if (isStart) {
        startDate = picked;
        if (!endDate.isAfter(startDate)) {
          endDate = startDate.add(const Duration(days: 1));
        }
      } else {
        endDate = picked;
      }
    });
  }

  bool get _mapsSupported {
    return kGoogleMapsEnabled &&
        (kIsWeb ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  @override
  void initState() {
    super.initState();
    memberCtrl = TextEditingController();
    _memberSuggestionsFuture = _loadMemberSuggestions();
  }

  Future<List<String>> _loadMemberSuggestions() async {
    final snapshot = await FirebaseFirestore.instance
        .collectionGroup('members')
        .get();

    final names = <String>{};
    for (final doc in snapshot.docs) {
      final name = (doc.data()['name'] as String?)?.trim() ?? '';
      if (name.isNotEmpty && !name.contains('@')) {
        names.add(name);
      }
    }
    return names.toList();
  }

  Future<DestinationSelection?> _showDestinationSearchDialog() async {
    final controller = TextEditingController(text: destinationLabel);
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
              onPressed: () {
                Navigator.pop(context, controller.text.trim());
              },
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

      if (selected == null) return null;
      if (selected.label == '__manual__') {
        return _showManualDestinationDialog(initialLabel: query.trim());
      }
      return selected;
    } catch (error) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Map search failed, saved name only: $error')),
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
      text: initialLabel ?? destinationLabel,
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
    DestinationSelection? result;

    if (_mapsSupported) {
      result = await Navigator.of(context).push<DestinationSelection>(
        MaterialPageRoute(
          builder: (_) => DestinationPickerScreen(
            initialLocation: destinationLatLng,
            initialLabel: destinationLabel.isNotEmpty ? destinationLabel : null,
          ),
        ),
      );
    } else {
      result = await _showDestinationSearchDialog();
    }

    if (result == null || result.label.isEmpty) return;

    setState(() {
      destinationLabel = result!.label;
      destinationLatLng = result.location;
    });
  }

  Future<void> createTrip() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(authServiceProvider).currentUser;
    if (currentUser == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to create trip while signed out.'),
        ),
      );
      return;
    }

    final repo = ref.read(tripRepositoryProvider);
    final userEmail = currentUser.email?.toLowerCase().trim();
    final ownerName = currentUser.displayName ?? 'Owner';
    final ownerId = currentUser.uid;

    final trip = TripModel(
      id: '',
      name: nameCtrl.text.trim(),
      description: descCtrl.text.trim(),
      destination: destinationLabel.isNotEmpty
          ? destinationLabel
          : 'Destination not set',
      destinationLatitude: destinationLatLng?.latitude,
      destinationLongitude: destinationLatLng?.longitude,
      startDate: startDate,
      endDate: endDate,
      currency: currency,
      budget: double.tryParse(budgetCtrl.text) ?? 0,
      ownerId: ownerId,
      adminIds: [ownerId],
      totalContributions: 0,
      totalExpenses: 0,
      status: TripStatus.draft,
      createdAt: DateTime.now(),
    );

    final memberModels = [
      MemberModel(
        id: '',
        name: ownerName,
        email: userEmail,
        userId: ownerId,
        role: MemberRole.owner,
        contributed: 0,
        isActive: true,
        status: TripMemberStatus.active,
        createdAt: DateTime.now(),
      ),
      ...members.map((e) {
        final normalizedEmail = e.contains('@') ? e.toLowerCase().trim() : null;
        return MemberModel(
          id: '',
          name: e,
          email: normalizedEmail,
          userId: null,
          role: MemberRole.viewer,
          contributed: 0,
          isActive: true,
          status: TripMemberStatus.active,
          createdAt: DateTime.now(),
        );
      }),
    ];

    await repo.createTrip(trip: trip, members: memberModels);

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Trip Created')));
    Navigator.pop(context, true);
  }

  InputDecoration _fieldDecoration(String label) {
    final scheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Widget _memberPreviewTile({
    required BuildContext context,
    required int index,
    required String name,
    required String role,
    VoidCallback? onRemove,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: CircleAvatar(
          radius: 15,
          child: Text('$index', style: const TextStyle(fontSize: 12)),
        ),
        title: Text(name, overflow: TextOverflow.ellipsis),
        subtitle: Text(role),
        trailing: onRemove == null
            ? const Icon(Icons.lock_outline, size: 18)
            : IconButton(
                tooltip: 'Remove member',
                icon: const Icon(Icons.close),
                onPressed: onRemove,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authStateProvider).asData?.value;
    final ownerDisplayName =
        currentUser?.displayName ?? currentUser?.email ?? 'You';

    return Scaffold(
      appBar: AppBar(title: const Text('Create Trip')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Plan your next adventure',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Set up a destination, budget, dates and invite your crew.',
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withAlpha((0.7 * 255).round()),
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: nameCtrl,
                decoration: _fieldDecoration('Trip Name'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a trip name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: descCtrl,
                maxLines: 3,
                decoration: _fieldDecoration('Description'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please add a short description';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickDate(isStart: true),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text('Start Date'),
                          const SizedBox(height: 8),
                          Text(_formatDate(startDate)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickDate(isStart: false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text('End Date'),
                          const SizedBox(height: 8),
                          Text(_formatDate(endDate)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: budgetCtrl,
                      keyboardType: TextInputType.number,
                      decoration: _fieldDecoration('Budget'),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter a budget';
                        }
                        if (double.tryParse(value) == null) {
                          return 'Enter a valid amount';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: currency,
                      items: currencyOptions
                          .map(
                            (code) => DropdownMenuItem(
                              value: code,
                              child: Text(code),
                            ),
                          )
                          .toList(),
                      decoration: _fieldDecoration('Currency'),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          currency = value;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: _chooseDestination,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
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
                      const SizedBox(width: 14),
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
                              destinationLabel.isEmpty
                                  ? 'Search and select a map location'
                                  : destinationLabel,
                              style: TextStyle(
                                color: destinationLabel.isEmpty
                                    ? Theme.of(context).hintColor
                                    : Theme.of(
                                        context,
                                      ).textTheme.bodyMedium?.color,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_right),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FutureBuilder<List<String>>(
                future: _memberSuggestionsFuture,
                builder: (context, snapshot) {
                  final suggestions = snapshot.data ?? [];
                  return Autocomplete<String>(
                    optionsBuilder: (textEditingValue) {
                      if (textEditingValue.text.isEmpty) {
                        return const Iterable<String>.empty();
                      }
                      return suggestions.where(
                        (name) => name.toLowerCase().contains(
                          textEditingValue.text.toLowerCase(),
                        ),
                      );
                    },
                    fieldViewBuilder:
                        (
                          context,
                          textEditingController,
                          focusNode,
                          onFieldSubmitted,
                        ) {
                          memberCtrl = textEditingController;
                          return TextFormField(
                            controller: memberCtrl,
                            focusNode: focusNode,
                            decoration: InputDecoration(
                              labelText: 'Add Member name or email',
                              prefixIcon: const Icon(Icons.person_add),
                              filled: true,
                              fillColor: Theme.of(context).colorScheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => addMember(memberCtrl.text),
                              ),
                            ),
                            onFieldSubmitted: (_) => addMember(memberCtrl.text),
                          );
                        },
                    onSelected: (selection) {
                      memberCtrl.text = selection;
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
              Column(
                children: [
                  _memberPreviewTile(
                    context: context,
                    index: 1,
                    name: ownerDisplayName,
                    role: 'Editor',
                  ),
                  ...members.asMap().entries.map((entry) {
                    final member = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _memberPreviewTile(
                        context: context,
                        index: entry.key + 2,
                        name: member,
                        role: 'Viewer',
                        onRemove: () {
                          setState(() {
                            members.remove(member);
                          });
                        },
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: createTrip,
                  child: const Text('Create Trip'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
