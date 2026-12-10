import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'addBucket.dart';
import 'constants/dream_placeholders.dart';
import 'constants/tag_constants.dart';
import 'constants/units.dart';
import 'models/bucket_list_item.dart';
import 'services/preferences_service.dart';
import 'utils/theme.dart';
import 'viewmodels/bucket_list_view_model.dart';
import 'widgets/dream_actions_sheet.dart';
import 'widgets/local_only_badge.dart';
import 'widgets/medium_rectangle_ad_widget.dart';
import 'widgets/universal_image.dart';

/// "reached in May" for reached dreams, the amount for open ones, else ''.
String dreamProgress(BucketListItem item) =>
    item.complete
        ? formatReachedDate(item.completedAt)
        : item.price == null
        ? ''
        : formatAmount(
          item.price!,
          item.unit ?? PreferencesService.defaultCurrency,
        );

String _capitalized(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Dream detail (Penpot 04): photo hero, read-only content and actions.
/// Editing happens in [AddBucketListScreen].
class ViewItemBucket extends StatelessWidget {
  const ViewItemBucket({super.key, required this.bucketlistitem});

  /// The dream as it was when opened; the live copy is read from the view
  /// model, so an edit or a reached toggle shows on return.
  final BucketListItem bucketlistitem;

  static const double heroHeight = 320;

  @override
  Widget build(BuildContext context) {
    final item =
        context.select<BucketListViewModel, BucketListItem?>((vm) {
          for (final i in vm.allItems) {
            if (i.id == bucketlistitem.id) return i;
          }
          return null;
        }) ??
        bucketlistitem;
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    final insets = MediaQuery.paddingOf(context);
    final progress = _capitalized(dreamProgress(item));
    final notes = item.details?.trim() ?? '';

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: heroHeight,
                  child: Hero(
                    tag: 'image_${item.id}',
                    child: UniversalImage(
                      imagePath: dreamImageOf(item),
                      width: double.infinity,
                      height: heroHeight,
                      fit: BoxFit.cover,
                      placeholder: ColoredBox(color: p.mist),
                      errorWidget: ColoredBox(color: p.mist),
                    ),
                  ),
                ),
                Positioned(
                  top: insets.top + 8,
                  left: 12,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.4),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                ),
              ],
            ),
            // The content sheet overlaps the bottom of the photo.
            Transform.translate(
              offset: const Offset(0, -AppTheme.sheetRadius),
              child: Container(
                decoration: BoxDecoration(
                  color: p.canvas,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppTheme.sheetRadius),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(20, 24, 20, 16 + insets.bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      item.item,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (progress.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        progress,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: p.mutedInk,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DreamStatusIndicator(DreamStatus.of(item)),
                    ),
                    if (item.tags.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final tag in item.tags)
                            Chip(
                              label: Text(TagConstants.getTagName(tag)),
                              shape: const StadiumBorder(),
                              side: BorderSide(color: p.mist),
                              backgroundColor: Colors.transparent,
                            ),
                        ],
                      ),
                    ],
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        notes,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 16,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed:
                          () => context
                              .read<BucketListViewModel>()
                              .toggleItemComplete(item),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: Text(
                        item.complete
                            ? 'Mark as not reached'
                            : 'Mark as reached',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) => AddBucketListScreen(
                                          existingItem: item,
                                        ),
                                  ),
                                ),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _delete(context, item),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: p.danger,
                              side: BorderSide(color: p.danger),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const MediumRectangleAdWidget(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, BucketListItem item) async {
    if (!await confirmDeleteDream(context) || !context.mounted) return;
    final viewModel = context.read<BucketListViewModel>();
    Navigator.pop(context);
    await viewModel.deleteBucketListItem(item.id);
  }
}
