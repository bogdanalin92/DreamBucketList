import 'package:flutter/material.dart';

import '../constants/dream_placeholders.dart';
import '../models/bucket_list_item.dart';
import '../services/firebase_services_factory.dart';
import '../services/interfaces/firebase_service_interface.dart';
import '../utils/theme.dart';
import '../widgets/dream_horizon.dart';
import '../widgets/dream_row.dart';
import '../widgets/shared_empty_state.dart';
import '../widgets/universal_image.dart';

/// Keeps the list clear of the system navigation bar (edge-to-edge).
EdgeInsets sharedListPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(0, 8, 0, 8 + MediaQuery.paddingOf(context).bottom);

/// "07 Friend's dreams": the dreams shared under [shareCode], read-only and
/// without ads. The friend's name is not shown: profiles are owner-only.
class SharedBucketListScreen extends StatefulWidget {
  const SharedBucketListScreen({
    super.key,
    required this.shareCode,
    this.firebaseService,
  });

  /// A code that passed `isValidShareCode`.
  final String shareCode;
  final FirebaseServiceInterface? firebaseService;

  @override
  State<SharedBucketListScreen> createState() => _SharedBucketListScreenState();
}

class _SharedBucketListScreenState extends State<SharedBucketListScreen> {
  late final FirebaseServiceInterface _firebaseService =
      widget.firebaseService ?? FirebaseServicesFactory().firestoreService;
  late Stream<List<BucketListItem>> _items = _load();

  Stream<List<BucketListItem>> _load() {
    final me = _firebaseService.currentUser?.uid;
    return _firebaseService
        .getSharedBucketListByUserId(widget.shareCode.trim())
        .map(
          (items) => [
            for (final i in items)
              if (i.userId != me) i,
          ],
        );
  }

  void _showDream(BucketListItem item) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    final progress = dreamProgress(item);
    final notes = item.details?.trim() ?? '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (context) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.inputRadius),
                  child: UniversalImage(
                    imagePath: dreamImageOf(item),
                    width: double.infinity,
                    height: 200,
                    fit: BoxFit.cover,
                    placeholder: ColoredBox(color: p.mist),
                    errorWidget: ColoredBox(color: p.mist),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  item.item,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (progress.isNotEmpty)
                  Text(
                    progress[0].toUpperCase() + progress.substring(1),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: p.mutedInk,
                    ),
                  ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(notes, style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Friend’s dreams')),
      body: StreamBuilder<List<BucketListItem>>(
        stream: _items,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            // Never show snapshot.error: it may be a raw permission-denied message.
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "Couldn't load shared dreams. Check your connection and try again.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => setState(() => _items = _load()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          final items = snapshot.data;
          if (items == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (items.isEmpty) return const SharedEmptyState(isOwnList: false);
          final reached = items.where((i) => i.complete).length;
          return ListView.builder(
            padding: sharedListPadding(context),
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        'Shared with you. You can look, not change.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: p.mutedInk,
                        ),
                      ),
                    ),
                    DreamHorizon(items: items),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                      child: Text(
                        '$reached of ${items.length} reached.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: p.mutedInk,
                        ),
                      ),
                    ),
                  ],
                );
              }
              final item = items[index - 1];
              return DreamRow(
                key: ValueKey(item.id),
                item: item,
                selected: false,
                onTap: () => _showDream(item),
                onLongPress: null,
                onMore: null,
                showMore: false,
              );
            },
          );
        },
      ),
    );
  }
}
