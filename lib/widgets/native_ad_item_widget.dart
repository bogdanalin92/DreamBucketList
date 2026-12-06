import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/ad_service.dart';
import 'native_ad_widget.dart';

/// A widget that handles showing native ads within lists
class NativeAdItemWidget extends StatelessWidget {
  const NativeAdItemWidget({
    Key? key,
    this.height = 124,
    this.margin = const EdgeInsets.symmetric(vertical: 8.0),
  }) : super(key: key);

  final double height;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: context.read<AdService>().adsEnabled,
    builder: (_, on, __) => on ? _content(context) : const SizedBox.shrink(),
  );

  Widget _content(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Outlined, flat card so ads read as distinct from shadowed dream cards.
    return Card(
      margin: margin,
      elevation: 0,
      color: scheme.surface, // matches the native ad background
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8.0),
        side: BorderSide(color: scheme.outline),
      ),
      child: NativeAdWidget(factoryId: 'listTile', height: height),
    );
  }
}
