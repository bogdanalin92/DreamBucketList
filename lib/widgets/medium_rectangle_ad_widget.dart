import 'package:flutter/material.dart';
import '../widgets/native_ad_widget.dart';

/// A medium rectangle native ad on the Horizon ad card, used at the bottom of
/// the detail and add screens. Collapses when no ad loads.
class MediumRectangleAdWidget extends StatelessWidget {
  const MediumRectangleAdWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => const NativeAdWidget(
    factoryId: 'mediumRectangle',
    height: 324,
    margin: EdgeInsets.symmetric(vertical: 8),
  );
}
