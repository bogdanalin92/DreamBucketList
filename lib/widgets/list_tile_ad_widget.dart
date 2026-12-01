import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/ad_service.dart';
import '../widgets/native_ad_widget.dart';

/// A widget that displays a native ad in a list tile format
class ListTileAdWidget extends StatelessWidget {
  const ListTileAdWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: context.read<AdService>().adsEnabled,
    builder: (_, on, __) => on ? _content(context) : const SizedBox.shrink(),
  );

  Widget _content(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: NativeAdWidget(
          factoryId: 'listTile',
          height: 100,
          customOptions: const {'listTileStyle': true},
        ),
      ),
    );
  }
}
