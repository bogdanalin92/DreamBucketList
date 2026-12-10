import 'package:flutter/material.dart';

import '../constants/dream_placeholders.dart';
import '../constants/tag_constants.dart';
import '../constants/units.dart';
import '../models/bucket_list_item.dart';
import '../services/preferences_service.dart';
import '../utils/theme.dart';
import 'local_only_badge.dart';
import 'universal_image.dart';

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

/// "Travel · $1,200.00" or "Travel · reached in May": first tag, then the
/// reached date for reached dreams or the amount for open ones.
String dreamSubtitle(BucketListItem item) {
  final s = [
    if (item.tags.isNotEmpty) TagConstants.getTagName(item.tags.first),
    dreamProgress(item),
  ].where((part) => part.isNotEmpty).join(' · ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// One dream in a list: photo, title, subtitle and status. [showMore]
/// hides the actions button on read-only lists.
///
/// Used by: Mainscreen, SharedBucketListScreen
class DreamRow extends StatelessWidget {
  const DreamRow({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
    this.showMore = true,
  });

  final BucketListItem item;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMore;
  final bool showMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    final subtitle = dreamSubtitle(item);
    return RepaintBoundary(
      child: Material(
        color: selected ? theme.colorScheme.primaryContainer : p.canvas,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.mist)),
            ),
            child: Row(
              children: [
                _thumbnail(p),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.item,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: p.mutedInk,
                          ),
                        ),
                      const SizedBox(height: 4),
                      DreamStatusIndicator(DreamStatus.of(item)),
                    ],
                  ),
                ),
                if (showMore)
                  IconButton(
                    tooltip: 'More actions',
                    icon: const Icon(Icons.more_horiz),
                    onPressed: onMore,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(DreamPalette p) => SizedBox(
    width: 64,
    height: 64,
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.inputRadius),
          child: Hero(
            tag: 'image_${item.id}',
            child: UniversalImage(
              imagePath: dreamImageOf(item),
              width: 64,
              height: 64,
              fit: BoxFit.cover,
              placeholder: ColoredBox(color: p.mist),
              errorWidget: ColoredBox(color: p.mist),
            ),
          ),
        ),
        if (item.complete)
          // Reached: a Dawn dot, as above the horizon. The subtitle says it.
          Positioned(
            right: 2,
            bottom: 2,
            child: ExcludeSemantics(
              child: CircleAvatar(
                radius: 10,
                backgroundColor: p.dawn,
                child: Icon(
                  Icons.check,
                  size: 14,
                  color: DreamPalette.light.ink,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
