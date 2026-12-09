import 'package:flutter/material.dart';
import 'native_ad_widget.dart';

/// The Horizon ad card between Home rows. The native view paints the
/// `adCard` surface itself, so the card disappears with a failed load.
class NativeAdItemWidget extends StatelessWidget {
  const NativeAdItemWidget({
    Key? key,
    this.height = 124,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  }) : super(key: key);

  final double height;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) =>
      NativeAdWidget(factoryId: 'listTile', height: height, margin: margin);
}
