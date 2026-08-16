import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tripledger/features/ledger/ledger_service.dart';
import 'package:tripledger/features/settlement/settlement_controller.dart';
import 'package:tripledger/features/settlement/settlement_screen.dart';
import 'package:tripledger/features/trips/members_screen.dart';
import 'package:tripledger/features/trips/trip_settings_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/confirm_delete.dart';
import '../../core/utils/formatters.dart' as app_formatters;
import '../../data/models/member_model.dart';
import '../../state/providers/auth_provider.dart';
import '../../state/providers/trip_provider.dart';

class TripDashboardScreen extends ConsumerWidget {
  final String tripId;

  const TripDashboardScreen({super.key, required this.tripId});

  // ================= FORMAT MONEY =================
  String currencySymbol(String code) {
    const symbols = {
      "USD": "\$",
      "EUR": "€",
      "GBP": "£",
      "BDT": "৳",
      "INR": "₹",
      "JPY": "¥",
    };

    return symbols[code] ?? code;
  }

  String formatMoney(double amount, String currencyCode) {
    final symbol = currencySymbol(currencyCode);
    return "$symbol ${amount.toStringAsFixed(2)}";
  }

  // ================= FORMAT TIME =================
  String formatTime(Timestamp? ts) {
    if (ts == null) return "";

    final date = ts.toDate();
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '${date.day}/${date.month}/${date.year} • $hour:$minute $period';
  }

  String formatDate(Timestamp? ts) {
    if (ts == null) return '';
    final date = ts.toDate();
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> _refreshTrip(DocumentReference tripRef) async {
    await tripRef.get();
  }

  Future<void> _deleteLedgerEntry(
    BuildContext context,
    String tripId,
    String ledgerId,
    LedgerService ledgerService,
  ) async {
    final shouldDelete = await confirmDelete(context);
    if (!shouldDelete) return;

    try {
      await ledgerService.deleteLedgerEntry(tripId: tripId, ledgerId: ledgerId);
      SettlementController.markDirty(tripId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Ledger entry deleted.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to delete ledger entry: $error')),
      );
    }
  }

  bool _isEditor(
    Map<String, dynamic> tripData,
    List<MemberModel> members,
    String? uid,
  ) {
    if (uid == null || uid.isEmpty) return false;
    final ownerId = tripData['ownerId'] as String? ?? '';
    final adminIds =
        (tripData['adminIds'] as List<dynamic>?)?.cast<String>() ?? const [];
    if (uid == ownerId || adminIds.contains(uid)) return true;
    return members.any(
      (member) =>
          member.userId == uid &&
          member.status == TripMemberStatus.active &&
          (member.role == MemberRole.owner || member.role == MemberRole.admin),
    );
  }

  String _dateGroupLabel(Timestamp? timestamp) {
    if (timestamp == null) return 'Unknown date';

    final date = timestamp.toDate();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entryDay = DateTime(date.year, date.month, date.day);
    final difference = today.difference(entryDay).inDays;

    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';
    return app_formatters.formatDate(timestamp);
  }

  // ================= LEDGER SHEET =================
  void _openLedgerSheet(
    BuildContext context,
    String title,
    Stream<QuerySnapshot> stream,
    String currencyCode,
    String tripId,
    LedgerService ledgerService,
    bool canEdit,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) {
        return SizedBox(
          height: MediaQuery.of(context).size.height * 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: stream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text(snapshot.error.toString()));
                    }

                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = List.of(snapshot.data!.docs);

                    if (docs.isEmpty) {
                      return const Center(child: Text("No records"));
                    }

                    docs.sort((a, b) {
                      final aData = a.data() as Map<String, dynamic>;
                      final bData = b.data() as Map<String, dynamic>;

                      final aTs = aData['createdAt'];
                      final bTs = bData['createdAt'];

                      final aDate = aTs is Timestamp
                          ? aTs.toDate()
                          : DateTime.fromMillisecondsSinceEpoch(0);
                      final bDate = bTs is Timestamp
                          ? bTs.toDate()
                          : DateTime.fromMillisecondsSinceEpoch(0);

                      return bDate.compareTo(aDate);
                    });

                    final groupedDocs = <String, List<QueryDocumentSnapshot>>{};
                    for (final doc in docs) {
                      final data = doc.data() as Map<String, dynamic>;
                      final ts = data['createdAt'];
                      final label = _dateGroupLabel(
                        ts is Timestamp ? ts : null,
                      );
                      groupedDocs.putIfAbsent(label, () => []).add(doc);
                    }

                    return ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: groupedDocs.entries.expand((entry) {
                        return [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                            child: Text(
                              entry.key,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          ...entry.value.map((doc) {
                            final data = doc.data() as Map<String, dynamic>;
                            final entryType = data['type'] ?? '';
                            final amount = (data['amount'] ?? 0).toDouble();
                            final note = data['note'] ?? '';
                            final member = data['memberName'] ?? '';
                            final category = data['category'] ?? '';
                            final ts = data['createdAt'];

                            final titleText = entryType == 'contribution'
                                ? (member.isNotEmpty ? member : 'Contribution')
                                : (category.isNotEmpty ? category : 'Expense');

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: ListTile(
                                title: Text(titleText),
                                subtitle: Text(
                                  "${app_formatters.formatTimestamp(ts is Timestamp ? ts : null)}"
                                  "${note.isNotEmpty ? "\n$note" : ""}",
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      app_formatters.formatMoney(
                                        amount,
                                        currencyCode,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (canEdit) ...[
                                      const SizedBox(width: 4),
                                      IconButton(
                                        tooltip: 'Edit',
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () {
                                          if (entryType == 'expense') {
                                            showEditExpenseSheet(
                                              context,
                                              tripId,
                                              doc.id,
                                              data,
                                              ledgerService,
                                            );
                                          } else if (entryType ==
                                              'contribution') {
                                            showEditContributionSheet(
                                              context,
                                              tripId,
                                              doc.id,
                                              data,
                                              ledgerService,
                                            );
                                          }
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => _deleteLedgerEntry(
                                          context,
                                          tripId,
                                          doc.id,
                                          ledgerService,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          }),
                        ];
                      }).toList(),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void openContributionList(
    BuildContext context,
    String tripId,
    String currencyCode,
    LedgerService ledgerService,
    bool canEdit,
  ) {
    final stream = FirebaseFirestore.instance
        .collection('trips')
        .doc(tripId)
        .collection('ledger')
        .where('type', isEqualTo: 'contribution')
        .snapshots();

    _openLedgerSheet(
      context,
      "Contributions",
      stream,
      currencyCode,
      tripId,
      ledgerService,
      canEdit,
    );
  }

  void openExpenseList(
    BuildContext context,
    String tripId,
    String currencyCode,
    LedgerService ledgerService,
    bool canEdit,
  ) {
    final stream = FirebaseFirestore.instance
        .collection('trips')
        .doc(tripId)
        .collection('ledger')
        .where('type', isEqualTo: 'expense')
        .snapshots();

    _openLedgerSheet(
      context,
      "Expenses",
      stream,
      currencyCode,
      tripId,
      ledgerService,
      canEdit,
    );
  }

  void openSettlementScreen(
    BuildContext context,
    String tripId,
    String tripName,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettlementScreen(tripId: tripId, tripName: tripName),
      ),
    );
  }

  void openMembersScreen(BuildContext context, String tripId) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => MembersScreen(tripId: tripId)));
  }

  void openTripSettingsScreen(BuildContext context, String tripId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TripSettingsScreen(tripId: tripId)),
    );
  }

  Future<void> openDestinationInMaps({
    required BuildContext context,
    required double? latitude,
    required double? longitude,
    required String? label,
  }) async {
    final query = latitude != null && longitude != null
        ? '$latitude,$longitude'
        : label?.trim();
    if (query == null || query.isEmpty) return;

    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  // ================= DATE PICKER =================
  Future<DateTime?> pickDateTime(BuildContext context) async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: DateTime.now(),
    );

    if (date == null || !context.mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );

    if (!context.mounted) return null;
    if (time == null) return DateTime(date.year, date.month, date.day);

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripRef = FirebaseFirestore.instance.collection('trips').doc(tripId);
    final ledgerService = ref.read(ledgerServiceProvider);
    final currentUser = ref.watch(authStateProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Trip Dashboard"),
        actions: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: tripRef.snapshots(),
            builder: (context, menuSnapshot) {
              final menuData = menuSnapshot.data?.data() ?? {};
              final ownerId = menuData['ownerId'] as String? ?? '';
              final adminIds =
                  (menuData['adminIds'] as List<dynamic>?)?.cast<String>() ??
                  const <String>[];
              final canOpenSettings =
                  currentUser != null &&
                  (currentUser.uid == ownerId ||
                      adminIds.contains(currentUser.uid));

              return PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'settings') {
                    openTripSettingsScreen(context, tripId);
                  } else if (value == 'members') {
                    openMembersScreen(context, tripId);
                  }
                },
                itemBuilder: (context) {
                  return [
                    const PopupMenuItem(
                      value: 'members',
                      child: Text('Members'),
                    ),
                    if (canOpenSettings)
                      const PopupMenuItem(
                        value: 'settings',
                        child: Text('Trip Settings'),
                      ),
                  ];
                },
              );
            },
          ),
        ],
      ),

      body: StreamBuilder<DocumentSnapshot>(
        stream: tripRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text("Trip not found"));
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final membersStream = tripRef.collection('members').snapshots();
          final currencyCode =
              data['baseCurrency'] ?? data['currency'] ?? 'BDT';

          final budget = (data['budget'] ?? 0).toDouble();
          final totalExpenses = (data['totalExpenses'] ?? 0).toDouble();
          final totalContributions = (data['totalContributions'] ?? 0)
              .toDouble();

          final cashRemaining = totalContributions - totalExpenses;
          final budgetRemaining = budget - totalExpenses;
          final destination = data['destination'] as String?;
          final destinationLatitude = (data['destinationLatitude'] as num?)
              ?.toDouble();
          final destinationLongitude = (data['destinationLongitude'] as num?)
              ?.toDouble();
          final startDate = data['startDate'] as Timestamp?;
          final endDate = data['endDate'] as Timestamp?;
          final dateText = startDate != null && endDate != null
              ? '${app_formatters.formatDate(startDate)} to ${app_formatters.formatDate(endDate)}'
              : 'Dates not set';

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: membersStream,
            builder: (context, membersSnapshot) {
              final members =
                  membersSnapshot.data?.docs
                      .map((doc) => MemberModel.fromMap(doc.id, doc.data()))
                      .toList() ??
                  const <MemberModel>[];
              final canEdit = _isEditor(data, members, currentUser?.uid);

              return RefreshIndicator(
                onRefresh: () => _refreshTrip(tripRef),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      data['name'] ?? '',
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => openDestinationInMaps(
                        context: context,
                        latitude: destinationLatitude,
                        longitude: destinationLongitude,
                        label: destination,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.place,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                destination?.isNotEmpty == true
                                    ? destination!
                                    : 'Destination not set',
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ),
                            const Icon(Icons.open_in_new, size: 16),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_month,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          dateText,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _card(
                      context,
                      "Cash Remaining",
                      app_formatters.formatMoney(cashRemaining, currencyCode),
                      isWide: true,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _card(
                            context,
                            "Budget",
                            app_formatters.formatMoney(budget, currencyCode),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _card(
                            context,
                            "Budget Remaining",
                            app_formatters.formatMoney(
                              budgetRemaining,
                              currencyCode,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _clickableCard(
                            context,
                            "Trip Fund",
                            app_formatters.formatMoney(
                              totalContributions,
                              currencyCode,
                            ),
                            onTap: () => openContributionList(
                              context,
                              tripId,
                              currencyCode,
                              ledgerService,
                              canEdit,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _clickableCard(
                            context,
                            "Total Spent",
                            app_formatters.formatMoney(
                              totalExpenses,
                              currencyCode,
                            ),
                            onTap: () => openExpenseList(
                              context,
                              tripId,
                              currencyCode,
                              ledgerService,
                              canEdit,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Builder(
                      builder: (context) {
                        final cachedResult =
                            SettlementController.getCachedResult(tripId);
                        final previewAvailable =
                            cachedResult != null &&
                            !SettlementController.isDirty(tripId);
                        if (!previewAvailable) {
                          return const SizedBox.shrink();
                        }

                        final oweCount = cachedResult.balances
                            .where((b) => b.netBalance < 0)
                            .length;
                        final receiveCount = cachedResult.balances
                            .where((b) => b.netBalance > 0)
                            .length;
                        final previewText = oweCount > 0 || receiveCount > 0
                            ? '$oweCount people owe money • $receiveCount people receive'
                            : 'No settlement required';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            previewText,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => openSettlementScreen(
                          context,
                          tripId,
                          data['name'] as String? ?? 'Trip',
                        ),
                        icon: const Icon(Icons.account_tree),
                        label: const Text("Settle Up"),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (canEdit) ...[
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                showAddContributionSheet(
                                  context,
                                  tripId,
                                  ledgerService,
                                  currentUserId: currentUser?.uid,
                                  currentUserName:
                                      currentUser?.displayName ??
                                      currentUser?.email,
                                );
                              },
                              icon: const Icon(Icons.account_balance_wallet),
                              label: const Text("Add Contribution"),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                showAddExpenseSheet(
                                  context,
                                  tripId,
                                  ledgerService,
                                  currentUserId: currentUser?.uid,
                                  currentUserName:
                                      currentUser?.displayName ??
                                      currentUser?.email,
                                );
                              },
                              icon: const Icon(Icons.receipt_long),
                              label: const Text("Add Expense"),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Icon(
                                Icons.visibility_outlined,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Viewer access: you can view ledgers and settlements, but only editors can add transactions.',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ================= CARD =================
  Widget _card(
    BuildContext context,
    String title,
    String value, {
    bool isWide = false,
  }) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(isWide ? 18 : 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: isWide
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              textAlign: isWide ? TextAlign.start : TextAlign.center,
              style: TextStyle(
                fontSize: isWide ? 24 : 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _clickableCard(
    BuildContext context,
    String title,
    String value, {
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap to view detail',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void showEditExpenseSheet(
    BuildContext context,
    String tripId,
    String ledgerId,
    Map<String, dynamic> data,
    LedgerService ledgerService,
  ) {
    final amountController = TextEditingController(
      text: ((data['amount'] as num? ?? 0).toDouble()).toStringAsFixed(2),
    );
    final noteController = TextEditingController(
      text: data['note'] as String? ?? '',
    );

    String category = data['category'] as String? ?? "ðŸ½ï¸ Food";
    bool isSaving = false;
    final categories = [
      "ðŸ½ï¸ Food",
      "ðŸ¨ Hotel",
      "ðŸš• Transport",
      "ðŸ›ï¸ Shopping",
      "ðŸŽŸï¸ Activities",
      "âœ¨ Other",
    ];
    if (!categories.contains(category)) {
      categories.add(category);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final media = MediaQuery.of(context);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: media.viewInsets.bottom + media.padding.bottom + 24,
                  left: 16,
                  right: 16,
                  top: 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Edit Expense',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      items: categories
                          .map(
                            (item) => DropdownMenuItem(
                              value: item,
                              child: Text(item),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          category = value;
                        });
                      },
                      decoration: const InputDecoration(labelText: 'Category'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Amount'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final amount =
                                    double.tryParse(amountController.text) ?? 0;
                                if (amount <= 0) return;

                                setState(() {
                                  isSaving = true;
                                });
                                try {
                                  await ledgerService.updateExpense(
                                    tripId: tripId,
                                    ledgerId: ledgerId,
                                    amount: amount,
                                    category: category,
                                    note: noteController.text.trim(),
                                  );
                                  SettlementController.markDirty(tripId);
                                  if (context.mounted) Navigator.pop(context);
                                } catch (error) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to update expense: $error',
                                      ),
                                    ),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setState(() {
                                      isSaving = false;
                                    });
                                  }
                                }
                              },
                        child: Text(isSaving ? 'Saving...' : 'Save Expense'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> showEditContributionSheet(
    BuildContext context,
    String tripId,
    String ledgerId,
    Map<String, dynamic> data,
    LedgerService ledgerService,
  ) async {
    final amountController = TextEditingController(
      text: ((data['amount'] as num? ?? 0).toDouble()).toStringAsFixed(2),
    );
    final membersSnapshot = await FirebaseFirestore.instance
        .collection('trips')
        .doc(tripId)
        .collection('members')
        .get();

    if (!context.mounted) return;
    final activeMembers = membersSnapshot.docs.where((doc) {
      final data = doc.data();
      final status = data['status'] as String? ?? 'active';
      final isActive = data['isActive'] as bool? ?? true;
      return isActive && status == 'active';
    }).toList();
    if (activeMembers.isEmpty) return;

    String selectedMemberId = data['memberId'] as String? ?? '';
    if (!activeMembers.any((doc) => doc.id == selectedMemberId)) {
      selectedMemberId = activeMembers.first.id;
    }
    String selectedMemberName =
        activeMembers
                .firstWhere((doc) => doc.id == selectedMemberId)
                .data()['name']
            as String? ??
        'Member';
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final media = MediaQuery.of(context);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: media.viewInsets.bottom + media.padding.bottom + 24,
                  left: 16,
                  right: 16,
                  top: 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Edit Contribution',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedMemberId,
                      items: activeMembers.map((doc) {
                        final name = doc.data()['name'] as String? ?? 'Member';
                        return DropdownMenuItem(
                          value: doc.id,
                          child: Text(name),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          selectedMemberId = value;
                          selectedMemberName =
                              activeMembers
                                      .firstWhere((doc) => doc.id == value)
                                      .data()['name']
                                  as String? ??
                              'Member';
                        });
                      },
                      decoration: const InputDecoration(labelText: 'Member'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Amount'),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final amount =
                                    double.tryParse(amountController.text) ?? 0;
                                if (amount <= 0) return;

                                setState(() {
                                  isSaving = true;
                                });
                                try {
                                  await ledgerService.updateContribution(
                                    tripId: tripId,
                                    ledgerId: ledgerId,
                                    memberId: selectedMemberId,
                                    memberName: selectedMemberName,
                                    amount: amount,
                                  );
                                  SettlementController.markDirty(tripId);
                                  if (context.mounted) Navigator.pop(context);
                                } catch (error) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to update contribution: $error',
                                      ),
                                    ),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setState(() {
                                      isSaving = false;
                                    });
                                  }
                                }
                              },
                        child: Text(
                          isSaving ? 'Saving...' : 'Save Contribution',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ================= EXPENSE =================
  void showAddExpenseSheet(
    BuildContext context,
    String tripId,
    LedgerService ledgerService, {
    String? currentUserId,
    String? currentUserName,
  }) {
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    String category = "🍽️ Food";
    DateTime? selectedDateTime;
    bool isSaving = false;

    final categories = [
      "🍽️ Food",
      "🏨 Hotel",
      "🚕 Transport",
      "🛍️ Shopping",
      "🎟️ Activities",
      "✨ Other",
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final media = MediaQuery.of(context);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: media.viewInsets.bottom + media.padding.bottom + 24,
                  left: 16,
                  right: 16,
                  top: 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "Add Expense",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: category,
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() {
                          category = value!;
                        });
                      },
                      decoration: const InputDecoration(labelText: "Category"),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: "Amount"),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        labelText: "Note (optional)",
                      ),
                    ),

                    const SizedBox(height: 12),

                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await pickDateTime(context);

                        if (!context.mounted || picked == null) return;

                        setState(() {
                          selectedDateTime = picked;
                        });
                      },
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        selectedDateTime == null
                            ? "Select Date & Time (optional)"
                            : app_formatters.formatDateTime(selectedDateTime!),
                      ),
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final amount =
                                    double.tryParse(amountController.text) ?? 0;

                                if (amount <= 0) return;

                                setState(() {
                                  isSaving = true;
                                });

                                try {
                                  await ledgerService.addExpense(
                                    tripId: tripId,
                                    amount: amount,
                                    category: category,
                                    note: noteController.text,
                                    createdAt: selectedDateTime,
                                    createdByUserId: currentUserId,
                                    createdByName: currentUserName,
                                  );

                                  SettlementController.markDirty(tripId);

                                  if (!context.mounted) return;
                                  Navigator.pop(context);
                                } catch (error) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to save expense: $error',
                                      ),
                                    ),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setState(() {
                                      isSaving = false;
                                    });
                                  }
                                }
                              },
                        child: isSaving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text("Add Expense"),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ================= CONTRIBUTION =================
  void showAddContributionSheet(
    BuildContext context,
    String tripId,
    LedgerService ledgerService, {
    String? currentUserId,
    String? currentUserName,
  }) async {
    final amountController = TextEditingController();

    DateTime? selectedDateTime;
    bool isSaving = false;

    final membersSnapshot = await FirebaseFirestore.instance
        .collection('trips')
        .doc(tripId)
        .collection('members')
        .get();

    if (!context.mounted) return;
    final activeMemberDocs = membersSnapshot.docs.where((doc) {
      final data = doc.data();
      final status = data['status'] as String? ?? 'active';
      final isActive = data['isActive'] as bool? ?? true;
      return isActive && status == 'active';
    }).toList();

    if (activeMemberDocs.isEmpty) return;

    String selectedMemberId = activeMemberDocs.first.id;
    String selectedMemberName = activeMemberDocs.first['name'];
    bool applyToAll = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final media = MediaQuery.of(context);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: media.viewInsets.bottom + media.padding.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "Add Contribution",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 16),

                    CheckboxListTile(
                      value: applyToAll,
                      onChanged: (value) {
                        setState(() {
                          applyToAll = value ?? false;
                        });
                      },
                      title: const Text('Everyone contributes the same amount'),
                      subtitle: const Text(
                        'Create one contribution per member with the same amount.',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),

                    const SizedBox(height: 8),

                    DropdownButtonFormField<String>(
                      initialValue: selectedMemberId,
                      items: activeMemberDocs.map((doc) {
                        return DropdownMenuItem(
                          value: doc.id,
                          child: Text(doc['name']),
                        );
                      }).toList(),
                      onChanged: applyToAll
                          ? null
                          : (value) {
                              setState(() {
                                selectedMemberId = value!;
                                selectedMemberName = activeMemberDocs
                                    .firstWhere(
                                      (d) => d.id == selectedMemberId,
                                    )['name'];
                              });
                            },
                      decoration: InputDecoration(
                        labelText: "Member",
                        helperText: applyToAll
                            ? 'Disabled when everyone pays the same amount'
                            : null,
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: "Amount"),
                    ),

                    const SizedBox(height: 12),

                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await pickDateTime(context);

                        if (!context.mounted || picked == null) return;

                        setState(() {
                          selectedDateTime = picked;
                        });
                      },
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        selectedDateTime == null
                            ? "Select Date & Time (optional)"
                            : app_formatters.formatDateTime(selectedDateTime!),
                      ),
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final amount =
                                    double.tryParse(amountController.text) ?? 0;

                                if (amount <= 0) return;

                                setState(() {
                                  isSaving = true;
                                });

                                try {
                                  if (applyToAll) {
                                    await ledgerService.addContributionForAll(
                                      tripId: tripId,
                                      amount: amount,
                                      createdAt: selectedDateTime,
                                      createdByUserId: currentUserId,
                                      createdByName: currentUserName,
                                    );
                                  } else {
                                    await ledgerService.addContribution(
                                      tripId: tripId,
                                      memberId: selectedMemberId,
                                      memberName: selectedMemberName,
                                      amount: amount,
                                      createdAt: selectedDateTime,
                                      createdByUserId: currentUserId,
                                      createdByName: currentUserName,
                                    );
                                  }

                                  SettlementController.markDirty(tripId);

                                  if (!context.mounted) return;
                                  Navigator.pop(context);
                                } catch (error) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to save contribution: $error',
                                      ),
                                    ),
                                  );
                                } finally {
                                  if (context.mounted) {
                                    setState(() {
                                      isSaving = false;
                                    });
                                  }
                                }
                              },
                        child: isSaving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text("Add Contribution"),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
