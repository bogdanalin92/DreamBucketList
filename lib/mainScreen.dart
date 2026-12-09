import 'package:bucketlist/constants/tag_constants.dart';
import 'package:bucketlist/widgets/loading_overlay.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../addBucket.dart';
import '../viewItem.dart';
import 'models/bucket_list_item.dart';
import 'models/user_model.dart';
import 'viewmodels/bucket_list_view_model.dart';
import 'screens/profile_screen.dart';
import 'screens/shared_bucket_list_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/user_provider.dart';
import 'services/ad_service.dart';
import 'utils/theme.dart';
import 'widgets/backup_notice_dialog.dart';
import 'widgets/dream_actions_sheet.dart';
import 'widgets/dream_horizon.dart';
import 'widgets/local_only_badge.dart';
import 'widgets/native_ad_item_widget.dart';
import 'widgets/profile_avatar_button.dart';
import 'constants/dream_placeholders.dart';
import 'constants/units.dart';
import 'services/preferences_service.dart';
import 'widgets/universal_image.dart';

/// Bottom padding of the Home list: room for the FAB plus the system
/// navigation bar inset (edge-to-edge).
EdgeInsets homeListPadding(BuildContext context) =>
    EdgeInsets.only(bottom: 88 + MediaQuery.paddingOf(context).bottom);

/// "Travel · $1,200.00" or "Travel · reached in May": first tag, then the
/// reached date for reached dreams or the amount for open ones.
String dreamSubtitle(BucketListItem item) {
  final s = [
    if (item.tags.isNotEmpty) TagConstants.getTagName(item.tags.first),
    if (item.complete)
      formatReachedDate(item.completedAt)
    else if (item.price != null)
      formatAmount(
        item.price!,
        item.unit ?? PreferencesService.defaultCurrency,
      ),
  ].join(' · ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Home: the single root screen (Penpot 01/02/03).
class Mainscreen extends StatefulWidget {
  const Mainscreen({super.key});

  @override
  State<Mainscreen> createState() => _MainscreenState();
}

class _MainscreenState extends State<Mainscreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  bool _searchOpen = false;
  final Set<String> _selectedFilterTags = {};
  final Set<String> _selectedIds = {}; // multi-select "Back up selected"
  bool _backupNoticeChecked = false; // at most once per app session

  bool get _filtering =>
      _searchController.text.isNotEmpty || _selectedFilterTags.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final viewModel = context.read<BucketListViewModel>();
      _applyFilters();
      _maybeShowBackupNotice(viewModel);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _maybeShowBackupNotice(BucketListViewModel viewModel) async {
    if (_backupNoticeChecked) return;
    _backupNoticeChecked = true;
    if (!await viewModel.isBackupNoticeDue() || !mounted) return;
    await showBackupNoticeSheet(context, viewModel);
  }

  void _applyFilters() => context.read<BucketListViewModel>().applyFilters(
    _searchController.text,
    _selectedFilterTags.toList(),
  );

  void _clearFilters() {
    _searchController.clear();
    setState(_selectedFilterTags.clear);
    _applyFilters();
  }

  void _toggleSearch() {
    if (_searchOpen && _searchController.text.isNotEmpty) {
      _searchController.clear();
      _applyFilters();
    }
    setState(() => _searchOpen = !_searchOpen);
  }

  void _toggleTag(String? tagId) {
    setState(() {
      if (tagId == null) {
        _selectedFilterTags.clear();
      } else if (!_selectedFilterTags.remove(tagId)) {
        _selectedFilterTags.add(tagId);
      }
    });
    _applyFilters();
  }

  Future<void> _backUp(List<BucketListItem> items) async {
    final viewModel = context.read<BucketListViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    setState(_selectedIds.clear);
    final done = await viewModel.backUpItems(items);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          done == items.length
              ? (done == 1 ? 'Dream backed up' : '$done dreams backed up')
              : 'Could not back up every dream. Try again later.',
        ),
      ),
    );
  }

  Future<void> _toggleShare(BucketListItem item) async {
    final viewModel = context.read<BucketListViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Sharing needs a backed-up dream, as in the editor.
      final base =
          item.localOnly ? await viewModel.setDeviceOnly(item, false) : item;
      await viewModel.updateBucketListItem(
        base.copyWith(shareable: !item.shareable),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            item.shareable
                ? 'This dream is no longer shared.'
                : item.localOnly
                ? 'This dream is now backed up so others can see it.'
                : 'Friends with your share code can see this dream.',
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not change sharing. Try again later.'),
        ),
      );
    }
  }

  Future<void> _onMore(BucketListItem item, bool hasAccount) async {
    final action = await showDreamActionsSheet(
      context,
      item,
      hasAccount: hasAccount,
    );
    if (action == null || !mounted) return;
    final viewModel = context.read<BucketListViewModel>();
    switch (action) {
      case DreamAction.toggleReached:
        await viewModel.toggleItemComplete(item);
      case DreamAction.backUp:
        await _backUp([item]);
      case DreamAction.share:
        await _toggleShare(item);
      case DreamAction.edit:
        _openDetail(item, edit: true);
      case DreamAction.delete:
        if (await confirmDeleteDream(context)) {
          await viewModel.deleteBucketListItem(item.id);
        }
    }
  }

  void _toggleSelected(BucketListItem item) {
    setState(() {
      if (!_selectedIds.remove(item.id)) _selectedIds.add(item.id);
    });
  }

  void _push(Widget page) {
    FocusScope.of(context).unfocus();
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _openAdd() => _push(const AddBucketListScreen());

  void _openDetail(BucketListItem item, {bool edit = false}) =>
      _push(ViewItemBucket(bucketlistitem: item, startInEditMode: edit));

  @override
  Widget build(BuildContext context) {
    final hasAccount =
        !context.select<AuthProvider, bool>((a) => a.isAnonymous);
    return PopScope(
      // Back ends a multi-select first; otherwise Home closes the app.
      canPop: _selectedIds.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selectedIds.clear);
      },
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: LoadingOverlay(
          isLoading: context.select<BucketListViewModel, bool>(
            (vm) => vm.isLoading,
          ),
          message: 'Loading your dreams...',
          child: Scaffold(
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _selectedIds.isEmpty
                      ? _buildTopBar(context)
                      : _buildSelectionBar(context),
                  if (_searchOpen) _buildSearchField(),
                  Expanded(
                    child: Consumer<BucketListViewModel>(
                      builder:
                          (context, viewModel, _) => RefreshIndicator(
                            onRefresh: viewModel.fetchBucketList,
                            child: ValueListenableBuilder<bool>(
                              valueListenable:
                                  context.read<AdService>().adsEnabled,
                              builder:
                                  (_, adsOn, __) =>
                                      _buildList(viewModel, adsOn, hasAccount),
                            ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
            floatingActionButton:
                _selectedIds.isEmpty
                    ? FloatingActionButton(
                      tooltip: 'Add a dream',
                      onPressed: _openAdd,
                      child: const Icon(Icons.add),
                    )
                    : null,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final user = context.select<UserProvider, UserModel?>((u) => u.userModel);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'My dreams',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search',
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
          IconButton(
            tooltip: 'Sharing',
            icon: const Icon(Icons.people_outline),
            onPressed: () => _push(const SharedBucketListScreen()),
          ),
          ProfileAvatarButton(
            user: user,
            onPressed: () => _push(const ProfileScreen()),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: TextField(
      controller: _searchController,
      autofocus: true, // opened by a tap, so the keyboard is expected
      textInputAction: TextInputAction.search,
      decoration: const InputDecoration(
        hintText: 'Search your dreams',
        prefixIcon: Icon(Icons.search),
      ),
      // Filtering notifies the list; no setState, so a keystroke rebuilds
      // only the list and never the horizon header.
      onChanged: (_) => _applyFilters(),
    ),
  );

  Widget _buildSelectionBar(BuildContext context) {
    final items =
        context
            .read<BucketListViewModel>()
            .items
            .where((i) => _selectedIds.contains(i.id) && i.localOnly)
            .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel selection',
            onPressed: () => setState(_selectedIds.clear),
          ),
          Expanded(
            child: Text(
              '${items.length} selected',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.cloud_upload_outlined),
            label: const Text('Back up selected'),
            onPressed: items.isEmpty ? null : () => _backUp(items),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    BucketListViewModel viewModel,
    bool adsOn,
    bool hasAccount,
  ) {
    if (viewModel.isLoading && viewModel.allItems.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (viewModel.hasError) {
      return _Message(
        title: 'Could not load your dreams',
        body: viewModel.errorMessage,
        action: 'Try again',
        onAction: viewModel.fetchBucketList,
      );
    }

    final items = viewModel.items;
    final adService = context.read<AdService>();
    final entries = <Object>[];
    for (var i = 0; i < items.length; i++) {
      entries.add(items[i]);
      if (adsOn && adService.shouldShowAdAtPosition(i)) entries.add(_ad);
    }
    // Row keys map to their index in [entries], ads included.
    final indexById = <String, int>{
      for (var i = 0; i < entries.length; i++)
        if (entries[i] case final BucketListItem item) item.id: i,
    };

    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        const SliverToBoxAdapter(child: _HorizonHeader()),
        if (viewModel.allItems.isNotEmpty)
          SliverToBoxAdapter(child: _buildTagPills()),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child:
                _filtering
                    ? _Message(
                      title: 'No dreams match',
                      body: 'Try another word or tag.',
                      action: 'Clear filters',
                      onAction: _clearFilters,
                    )
                    : _Message(
                      title: 'Nothing on your horizon yet',
                      body:
                          'Add a dream. When you reach it, it rises above '
                          'the line.',
                      action: 'Add your first dream',
                      onAction: _openAdd,
                    ),
          )
        else
          SliverPadding(
            padding: homeListPadding(context),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final entry = entries[index];
                  if (entry is! BucketListItem) {
                    return const NativeAdItemWidget();
                  }
                  return _buildRow(entry, hasAccount);
                },
                childCount: entries.length,
                findChildIndexCallback:
                    (key) =>
                        key is ValueKey<String> ? indexById[key.value] : null,
              ),
            ),
          ),
      ],
    );
  }

  static const _ad = Object();

  Widget _buildTagPills() {
    final p = DreamPalette.of(context);
    Widget pill(String label, bool selected, String? tagId) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => _toggleTag(tagId),
        shape: const StadiumBorder(),
        side: BorderSide(color: selected ? p.ink : p.mist),
        color: WidgetStatePropertyAll(selected ? p.ink : Colors.transparent),
        labelStyle: TextStyle(
          color: selected ? p.canvas : p.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          pill('All', _selectedFilterTags.isEmpty, null),
          for (final id in TagConstants.allTagIds)
            pill(
              TagConstants.getTagName(id),
              _selectedFilterTags.contains(id),
              id,
            ),
        ],
      ),
    );
  }

  Widget _buildRow(BucketListItem item, bool hasAccount) {
    final selecting = _selectedIds.isNotEmpty;
    return _DreamRow(
      key: ValueKey(item.id),
      item: item,
      selected: _selectedIds.contains(item.id),
      onTap:
          selecting
              ? (item.localOnly ? () => _toggleSelected(item) : null)
              : () => _openDetail(item),
      onLongPress:
          hasAccount && item.localOnly && !item.isDeleted
              ? () => _toggleSelected(item)
              : null,
      onMore: selecting ? null : () => _onMore(item, hasAccount),
    );
  }
}

/// The horizon and its count. It watches only the full list, so search
/// keystrokes and tag taps do not rebuild it.
class _HorizonHeader extends StatelessWidget {
  const _HorizonHeader();

  @override
  Widget build(BuildContext context) {
    final all = context.select<BucketListViewModel, List<BucketListItem>>(
      (vm) => vm.allItems,
    );
    final reached = all.where((i) => i.complete).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DreamHorizon(items: all),
        if (all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text(
              '$reached of ${all.length} reached. '
              '${all.length - reached} still ahead.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: DreamPalette.of(context).mutedInk,
              ),
            ),
          ),
      ],
    );
  }
}

class _DreamRow extends StatelessWidget {
  const _DreamRow({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
  });

  final BucketListItem item;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMore;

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
                      DreamStatusIndicator(
                        item.localOnly
                            ? DreamStatus.localOnly
                            : item.shareable
                            ? DreamStatus.shared
                            : DreamStatus.backedUp,
                      ),
                    ],
                  ),
                ),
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

/// Centered title, text and one button: empty, no-results and error states.
class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: DreamPalette.of(context).mutedInk,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}
