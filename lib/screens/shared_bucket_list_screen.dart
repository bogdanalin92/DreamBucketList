import 'dart:io';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:bucketlist/screens/qr_code_screen.dart';
import 'package:bucketlist/screens/qr_scanner_screen.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:bucketlist/utils/qr_scanner_util.dart';
import 'package:bucketlist/widgets/shared_empty_state.dart';
import 'package:bucketlist/widgets/sign_in_to_share_prompt.dart';
import 'package:bucketlist/constants/dream_placeholders.dart';
import 'package:bucketlist/constants/units.dart';
import 'package:bucketlist/services/preferences_service.dart';
import 'package:bucketlist/widgets/universal_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/bucket_list_item.dart';
import '../services/firebase_services_factory.dart';
import '../utils/share_code.dart';

enum ViewMode { myShared, userShared }

/// Keeps the list clear of the system navigation bar (edge-to-edge).
EdgeInsets sharedListPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(8, 8, 8, 8 + MediaQuery.paddingOf(context).bottom);

class SharedBucketListScreen extends StatefulWidget {
  final FirebaseServiceInterface? firebaseService;
  const SharedBucketListScreen({super.key, this.firebaseService});

  @override
  State<SharedBucketListScreen> createState() => _SharedBucketListScreenState();
}

class _SharedBucketListScreenState extends State<SharedBucketListScreen>
    with SingleTickerProviderStateMixin {
  late final FirebaseServiceInterface _firebaseService;
  Stream<List<BucketListItem>>? _itemsStream;
  StreamSubscription<List<BucketListItem>>? _streamSubscription;
  final QRScannerUtil _qrScannerUtil = QRScannerUtil();
  final TextEditingController _uidController = TextEditingController();
  String? _currentUserUid;
  bool _isLoading = false;
  ViewMode _currentViewMode = ViewMode.myShared;
  late TabController _tabController;
  // Cache for user display names
  final Map<String, String> _userDisplayNames = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _firebaseService =
        widget.firebaseService ?? FirebaseServicesFactory().firestoreService;
    _loadUser();
    _loadOwnSharedItems();

    _tabController.addListener(() {
      if (_tabController.index == 0) {
        _loadOwnSharedItems();
      }
    });
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    _uidController.dispose();
    _tabController.dispose();
    _qrScannerUtil.close();
    super.dispose();
  }

  void _loadOwnSharedItems() {
    setState(() {
      _isLoading = true;
      _currentUserUid = _firebaseService.currentUser?.uid;
      _currentViewMode = ViewMode.myShared;
    });

    _streamSubscription?.cancel();

    final stream =
        _firebaseService.getBucketListStream().map((items) {
          if (mounted) {
            setState(() => _isLoading = false);
          }
          return items
              .where((item) => item.shareable && item.userId == _currentUserUid)
              .toList();
        }).asBroadcastStream();

    setState(() {
      _itemsStream = stream;
    });
  }

  void _loadUserItems(String uid) {
    uid = uid.trim();
    if (uid.isEmpty) {
      _loadOwnSharedItems();
      return;
    }

    if (!isValidShareCode(uid)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(invalidShareCodeMessage)));
      return;
    }

    final currentUserId = _firebaseService.currentUser?.uid;
    if (currentUserId != null && uid == currentUserId) {
      _loadOwnSharedItems();
      return;
    }

    setState(() {
      _isLoading = true;
      _currentUserUid = uid;
      _currentViewMode = ViewMode.userShared;
    });

    _streamSubscription?.cancel();

    final stream =
        _firebaseService.getSharedBucketListByUserId(uid).map((items) {
          if (mounted) setState(() => _isLoading = false);
          return currentUserId != null
              ? items.where((item) => item.userId != currentUserId).toList()
              : items;
        }).asBroadcastStream();

    setState(() {
      _itemsStream = stream;
    });
  }

  Future<void> _scanQRCode() async {
    final scannedUid = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const QRScannerScreen()),
    );

    if (scannedUid != null && scannedUid.isNotEmpty) {
      _uidController.text = scannedUid.trim();
      _loadUserItems(scannedUid);
    }
  }

  Future<void> _uploadQRCodeImage() async {
    try {
      setState(() => _isLoading = true);

      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );

      if (image == null) {
        setState(() => _isLoading = false);
        return;
      }

      final String? scannedUid = await _qrScannerUtil.scanQRFromImage(
        File(image.path),
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (scannedUid == null || scannedUid.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid QR code found in image')),
        );
        return;
      }

      if (!isValidShareCode(scannedUid)) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(invalidShareCodeMessage)));
        return;
      }

      _uidController.text = scannedUid.trim();
      _loadUserItems(scannedUid);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't read that QR code.")),
      );
    }
  }

  Future<String> _getUserDisplayName(String userId) async {
    if (_userDisplayNames.containsKey(userId)) {
      return _userDisplayNames[userId]!;
    }

    try {
      // First try to get display name from Firebase Auth if it's the current user
      if (userId == _firebaseService.currentUser?.uid) {
        final currentUser = _firebaseService.currentUser;
        if (currentUser?.displayName?.isNotEmpty == true) {
          _userDisplayNames[userId] = currentUser!.displayName!;
          return currentUser.displayName!;
        }
      }

      // If not current user or no display name, try Firestore
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(userId);
      final userData = await userRef.get();

      String displayName = userId;
      if (userData.exists) {
        displayName =
            userData.data()?['displayName'] ??
            userData.data()?['email']?.toString().split('@').first ??
            userId;
      }

      _userDisplayNames[userId] = displayName;
      return displayName;
    } catch (e) {
      return userId;
    }
  }

  Widget _buildBucketListContent() {
    return StreamBuilder<List<BucketListItem>>(
      stream: _itemsStream,
      builder: (context, snapshot) {
        // Checked before the spinner: an error never clears _isLoading.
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
                    onPressed:
                        () =>
                            _currentViewMode == ViewMode.myShared
                                ? _loadOwnSharedItems()
                                : _loadUserItems(_currentUserUid ?? ''),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }

        if (_isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return SharedEmptyState(
            isOwnList: _currentViewMode == ViewMode.myShared,
          );
        }

        final items = snapshot.data!;

        return ListView.builder(
          padding: sharedListPadding(context),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];

            return Card(
              margin: const EdgeInsets.only(bottom: 12.0),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                leading:
                    item.complete
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : const Icon(Icons.radio_button_unchecked),
                title: Text(
                  item.item,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle:
                    item.price != null
                        ? Text(
                          formatAmount(
                            item.price!,
                            item.unit ?? PreferencesService.defaultCurrency,
                          ),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        )
                        : null,

                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8.0),
                      child: UniversalImage(
                        imagePath: dreamImageOf(item),
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  if (item.details?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 16.0),
                      child: Text(
                        item.details!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FutureBuilder<String>(
                            future: _getUserDisplayName(item.userId),
                            builder: (context, snapshot) {
                              final displayName =
                                  _userDisplayNames[item.userId];
                              return Text(
                                'Shared by: $displayName',
                                style: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.copyWith(
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                ),
                              );
                            },
                          ),
                        ),
                        if (item.lastModified != null)
                          Text(
                            'Updated: ${_formatDate(item.lastModified!)}',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  Widget _buildMySharedTab() {
    if (_firebaseService.currentUser?.isAnonymous ?? false) {
      return const SignInToSharePrompt();
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Card(
            color: Theme.of(context).colorScheme.surfaceTint,
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const QRCodeScreen()),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Icon(
                      Icons.qr_code_2,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Sharing QR Code',
                            style: Theme.of(
                              context,
                            ).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap to view your QR code that others can scan',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        Expanded(child: _buildBucketListContent()),
      ],
    );
  }

  Widget _buildSearchTab() {
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _uidController,
                    decoration: InputDecoration(
                      labelText: 'Enter User ID or Scan QR Code',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: _scanQRCode,
                            tooltip: 'Scan QR Code',
                          ),
                          IconButton(
                            icon: const Icon(Icons.image),
                            onPressed: _uploadQRCodeImage,
                            tooltip: 'Upload QR Code Image',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed:
                        _isLoading
                            ? null
                            : () => _loadUserItems(_uidController.text),
                    icon: const Icon(Icons.search),
                    label: Text(
                      'Search Shared Dreams',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                        EdgeInsets.symmetric(vertical: 16.0),
                      ),
                      backgroundColor: WidgetStatePropertyAll<Color>(
                        theme.colorScheme.surfaceTint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Add a medium rectangle ad between search and results
        if (_currentViewMode == ViewMode.userShared)
          Expanded(child: _buildBucketListContent()),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Dreams'),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.surfaceTint,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.person_outline), text: 'My Shared'),
            Tab(icon: Icon(Icons.search), text: 'Search'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildMySharedTab(), _buildSearchTab()],
      ),
    );
  }

  void _loadUser() {
    if (_firebaseService.currentUser != null &&
        _firebaseService.currentUser!.isAnonymous) {
      _currentUserUid = _firebaseService.currentUser!.uid;
    }
  }
}
