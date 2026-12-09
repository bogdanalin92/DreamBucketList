import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/widgets/custom_text_form_field.dart';
import 'package:bucketlist/widgets/medium_rectangle_ad_widget.dart';
import 'package:bucketlist/widgets/optimized_filter_chip.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:provider/provider.dart';
import 'models/bucket_list_item.dart';
import 'viewmodels/bucket_list_view_model.dart';
import 'utils/image_picker_helper.dart';
import 'constants/input_limits.dart';
import 'widgets/backup_options.dart';
import 'constants/units.dart';
import 'services/preferences_service.dart';
import 'widgets/amount_field.dart';
import 'widgets/universal_image.dart';
import 'constants/tag_constants.dart'; // Import tag constants

class AddBucketListScreen extends StatefulWidget {
  const AddBucketListScreen({super.key});

  @override
  State<AddBucketListScreen> createState() => _AddBucketListScreenState();
}

class _AddBucketListScreenState extends State<AddBucketListScreen> {
  final _formKey = GlobalKey<FormState>();
  final _itemController = TextEditingController();
  final _priceController = TextEditingController();
  final _imageUrlController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _isComplete = false;
  String _unit = PreferencesService.defaultCurrency;
  bool _isShareable = false;
  bool _deviceOnly = false; // account users only; default off
  bool _isSubmitting = false;
  bool _isUploadingImage = false;

  // List to store selected tags
  final List<String> _selectedTags = [];
  final List<String> _tagIds = TagConstants.allTagIds;

  @override
  void dispose() {
    _itemController.dispose();
    _priceController.dispose();
    _imageUrlController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  bool get _hasDraft =>
      _itemController.text.trim().isNotEmpty ||
      _priceController.text.trim().isNotEmpty ||
      _imageUrlController.text.isNotEmpty ||
      _descriptionController.text.trim().isNotEmpty ||
      _selectedTags.isNotEmpty;

  /// Back with a draft asks first, so a stray swipe does not lose it.
  Future<void> _onBack() async {
    final navigator = Navigator.of(context);
    final discard =
        !_hasDraft ||
        await showDialog<bool>(
              context: context,
              builder:
                  (context) => AlertDialog(
                    title: const Text('Discard this dream?'),
                    content: const Text('What you typed will be lost.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Keep editing'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Discard'),
                      ),
                    ],
                  ),
            ) ==
            true;
    if (discard && mounted) navigator.pop();
  }

  // Toggle tag selection
  void _toggleTag(String tagId) {
    setState(() {
      if (_selectedTags.contains(tagId)) {
        _selectedTags.remove(tagId);
      } else if (_selectedTags.length >= maxTags) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can add up to $maxTags tags')),
        );
      } else {
        _selectedTags.add(tagId);
      }
    });
  }

  // Widget to build tag selector chips
  Widget _buildTagSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children:
              _tagIds.map((tagId) {
                final isSelected = _selectedTags.contains(tagId);

                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: OptimizedFilterChip(
                    key: ValueKey(tagId),
                    tagId: tagId,
                    isSelected: isSelected,
                    onSelected: (_) => _toggleTag(tagId),
                    textColor: Theme.of(context).colorScheme.onSurface,
                  ),
                );
              }).toList(),
        ),
      ],
    );
  }

  Future<void> _pickAndUploadImage() async {
    // Set uploading state to prevent multiple simultaneous uploads
    setState(() {
      _isUploadingImage = true;
    });

    try {
      final imagePath = await ImagePickerHelper.pickImage(
        context,
        warnIfTooLarge:
            !context.read<AuthProvider>().isAnonymous && !_deviceOnly,
      );
      if (imagePath != null && mounted) {
        setState(() {
          _imageUrlController.text = imagePath;
        });
      }
    } finally {
      // The page can be closed while the picker is open.
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _submitForm() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isSubmitting = true);
      // Hide keyboard
      FocusScope.of(context).unfocus();
      // Read before leaving: the page is gone once it pops.
      final messenger = ScaffoldMessenger.of(context);
      final errorColor = Theme.of(context).colorScheme.error;

      try {
        // Get the userId - we know it will exist since we always have at least anonymous auth
        final authProvider = context.read<AuthProvider>();
        final userId = authProvider.userId;

        final String? imagePath =
            _imageUrlController.text.trim().isEmpty
                ? null
                : _imageUrlController.text.trim();

        final amount = AmountField.parse(_priceController.text);
        final unit = _unit;
        if (amount != null && isCurrencyCode(unit)) {
          // The last currency used becomes the default for new dreams. Not
          // awaited: a failed preference write must not block the dream.
          unawaited(
            PreferencesService.getInstance()
                .then((prefs) => prefs.setDefaultCurrency(unit))
                // A failed write only loses the remembered default.
                .catchError((_) {}),
          );
        }

        final item = BucketListItem(
          userId: userId,
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          item: _itemController.text.trim(),
          price: amount,
          unit: amount == null ? null : unit,
          image: imagePath,
          details:
              _descriptionController.text.trim().isEmpty
                  ? null
                  : _descriptionController.text.trim(),
          shareable: _isShareable && !_deviceOnly && !authProvider.isAnonymous,
          localOnly: _deviceOnly,
          tags: List<String>.from(
            _selectedTags,
          ), // Ensure we create a new list from _selectedTags
        ).withCompletion(_isComplete);

        final viewModel = context.read<BucketListViewModel>();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Adding dream...'),
            duration: Duration(seconds: 1),
          ),
        );
        Navigator.pop(context); // back to Home
        await viewModel.addBucketListItem(item);
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Error adding dream: ${e.toString()}'),
            backgroundColor: errorColor,
          ),
        );
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAnonymous = context.watch<AuthProvider>().isAnonymous;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Add dream')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      CustomTextFormField(
                        controller: _itemController,
                        labelText: 'Dream Title',
                        prefixIcon: Icons.star_outline,
                        maxLength: maxTitleLength,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your dream';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      AmountField(
                        controller: _priceController,
                        unit: _unit,
                        onUnitChanged: (unit) => setState(() => _unit = unit),
                      ),
                      const SizedBox(height: 16),
                      // Tags section styled like other input fields
                      Container(
                        decoration: BoxDecoration(
                          color:
                              (theme.brightness == Brightness.dark
                                  ? Colors.grey[800]?.withOpacity(0.3)
                                  : Colors.grey[200]?.withOpacity(0.8)),
                          borderRadius: BorderRadius.circular(25),
                        ),

                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.local_offer_outlined,
                                  color:
                                      theme.brightness == Brightness.dark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Tags (optional)',
                                  style: TextStyle(
                                    color:
                                        theme.brightness == Brightness.dark
                                            ? Colors.grey[400]
                                            : Colors.grey[600],
                                    fontWeight: FontWeight.w500,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(children: [_buildTagSelector()]),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: CustomTextFormField(
                              controller: _imageUrlController,
                              labelText: 'Image (optional)',
                              prefixIcon: Icons.image_outlined,
                              keyboardType: TextInputType.url,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ElevatedButton(
                              onPressed:
                                  _isUploadingImage
                                      ? null
                                      : _pickAndUploadImage,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.secondary,
                                padding: const EdgeInsets.all(15),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child:
                                  _isUploadingImage
                                      ? SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                theme.colorScheme.onPrimary,
                                              ),
                                        ),
                                      )
                                      : const Icon(Icons.add_a_photo),
                            ),
                          ),
                        ],
                      ),
                      if (_imageUrlController.text.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: UniversalImage(
                            imagePath: _imageUrlController.text,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      CustomTextFormField(
                        controller: _descriptionController,
                        labelText: 'Description (optional)',
                        prefixIcon: Icons.description_outlined,
                        maxLines: 3,
                        maxLength: maxDetailsLength,
                        alignLabelWithHint: true,
                      ),
                      const SizedBox(height: 24),
                      // Row with toggle buttons and main button
                      Row(
                        children: [
                          // Already Completed Toggle (compact)
                          Container(
                            decoration: BoxDecoration(
                              color:
                                  _isComplete
                                      ? theme.colorScheme.primary.withOpacity(
                                        0.1,
                                      )
                                      : theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    _isComplete
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outline.withOpacity(
                                          0.3,
                                        ),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    setState(() {
                                      _isComplete = !_isComplete;
                                    });
                                  },
                                  icon: Icon(
                                    _isComplete
                                        ? Icons.check_circle
                                        : Icons.check_circle_outline,
                                    color:
                                        _isComplete
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.outline,
                                  ),
                                  tooltip: 'Mark as completed',
                                ),
                                IconButton(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder:
                                          (context) => AlertDialog(
                                            title: const Text(
                                              'Already Completed?',
                                            ),
                                            content: const Text(
                                              'Mark this option if you\'ve already achieved this dream. '
                                              'This helps you track your accomplishments.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed:
                                                    () =>
                                                        Navigator.pop(context),
                                                child: const Text('Got it'),
                                              ),
                                            ],
                                          ),
                                    );
                                  },
                                  icon: Icon(
                                    Icons.info_outline,
                                    size: 18,
                                    color: theme.colorScheme.outline,
                                  ),
                                  tooltip: 'More info',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Shareable Toggle (compact)
                          Container(
                            decoration: BoxDecoration(
                              color:
                                  _isShareable
                                      ? theme.colorScheme.primary.withOpacity(
                                        0.1,
                                      )
                                      : theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    _isShareable
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outline.withOpacity(
                                          0.3,
                                        ),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed:
                                      _isUploadingImage || isAnonymous
                                          ? null
                                          : () => setState(() {
                                            _isShareable = !_isShareable;
                                            if (_isShareable)
                                              _deviceOnly = false;
                                          }),
                                  icon: Icon(
                                    _isShareable
                                        ? Icons.share
                                        : Icons.share_outlined,
                                    color:
                                        _isShareable
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.outline,
                                  ),
                                  tooltip:
                                      isAnonymous
                                          ? 'Sign in with an account to share'
                                          : 'Make shareable',
                                ),
                                IconButton(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder:
                                          (context) => AlertDialog(
                                            title: const Text(
                                              'Shareable Dream',
                                            ),
                                            content: const Text(
                                              'Anyone with your share code can see this dream, including its photo.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed:
                                                    () =>
                                                        Navigator.pop(context),
                                                child: const Text('Got it'),
                                              ),
                                            ],
                                          ),
                                    );
                                  },
                                  icon: Icon(
                                    Icons.info_outline,
                                    size: 18,
                                    color: theme.colorScheme.outline,
                                  ),
                                  tooltip: 'More info',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Main Add Button (expanded)
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: ElevatedButton(
                                onPressed: _isSubmitting ? null : _submitForm,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primary,
                                  foregroundColor: theme.colorScheme.onPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child:
                                    _isSubmitting
                                        ? SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  theme.colorScheme.onPrimary,
                                                ),
                                          ),
                                        )
                                        : const Text(
                                          'Add to Bucket List',
                                          style: TextStyle(fontSize: 16),
                                        ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      BackupOptions(
                        isAnonymous: isAnonymous,
                        deviceOnly: _deviceOnly,
                        onDeviceOnlyChanged:
                            (v) => setState(() {
                              _deviceOnly = v;
                              if (v) _isShareable = false;
                            }),
                      ),

                      // Add native ad at bottom of form
                      const SizedBox(height: 32),
                      const MediumRectangleAdWidget(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
