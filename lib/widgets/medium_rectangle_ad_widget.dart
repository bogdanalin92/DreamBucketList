import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/ad_service.dart';
import '../widgets/native_ad_widget.dart';

/// A widget that displays a medium rectangle native ad
/// This is typically used at the bottom of detail views or as standalone ads
class MediumRectangleAdWidget extends StatelessWidget {
  const MediumRectangleAdWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: context.read<AdService>().adsEnabled,
    builder: (_, on, __) => on ? _content(context) : const SizedBox.shrink(),
  );

  Widget _content(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface, // matches the native ad
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).dividerColor.withOpacity(0.3),
        ),
      ),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: NativeAdWidget(factoryId: 'mediumRectangle', height: 324),
            ),
          ],
        ),
      ),
    );
  }
}
