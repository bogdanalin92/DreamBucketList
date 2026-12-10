import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'constants/input_limits.dart';
import 'constants/tag_constants.dart';
import 'constants/units.dart';
import 'models/bucket_list_item.dart';
import 'providers/auth_provider.dart';
import 'services/preferences_service.dart';
import 'utils/image_picker_helper.dart';
import 'utils/theme.dart';
import 'viewmodels/bucket_list_view_model.dart';
import 'widgets/amount_field.dart';
import 'widgets/custom_text_form_field.dart';
import 'widgets/medium_rectangle_ad_widget.dart';
import 'widgets/optimized_filter_chip.dart';
import 'widgets/universal_image.dart';

/// Add a dream, or edit [existingItem] (Penpot 05 "New dream"/"Edit dream").
class AddBucketListScreen extends StatefulWidget {
  const AddBucketListScreen({super.key, this.existingItem});

  /// The dream to edit; null adds a new one.
  final BucketListItem? existingItem;

  @override
  State<AddBucketListScreen> createState() => _AddBucketListScreenState();
}

class _AddBucketListScreenState extends State<AddBucketListScreen> {
  BucketListItem? get _original => widget.existingItem;

  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(text: _original?.item);
  late final _notesController = TextEditingController(text: _original?.details);
  late final _priceController = TextEditingController(
    text: AmountField.textOf(_original?.price),
  );
  late String? _image = _original?.image;
  late String? _unit = _startUnit;

  /// An amount from before units keeps null (shown in the default currency)
  /// until the user picks one; any other dream starts with the unit shown.
  String? get _startUnit =>
      _original?.price != null
          ? _original!.unit
          : PreferencesService.defaultCurrency;
  late bool _reached = _original?.complete ?? false;
  late bool _shareable = _original?.shareable ?? false;
  late bool _deviceOnly = _original?.localOnly ?? false; // accounts only
  late final List<String> _tags = [...?_original?.tags];
  bool _saving = false;
  bool _picking = false;

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  bool get _hasDraft {
    final o = _original;
    if (o == null) {
      return _titleController.text.trim().isNotEmpty ||
          _notesController.text.trim().isNotEmpty ||
          _priceController.text.trim().isNotEmpty ||
          _image != null ||
          _tags.isNotEmpty;
    }
    return _titleController.text != o.item ||
        _notesController.text != (o.details ?? '') ||
        _priceController.text != AmountField.textOf(o.price) ||
        _unit != _startUnit ||
        _image != o.image ||
        !listEquals(_tags, o.tags) ||
        _reached != o.complete ||
        _shareable != o.shareable ||
        _deviceOnly != o.localOnly;
  }

  /// Back with unsaved changes asks first, so a stray swipe does not lose them.
  Future<void> _onBack() async {
    final navigator = Navigator.of(context);
    final discard =
        !_hasDraft ||
        await showDialog<bool>(
              context: context,
              builder:
                  (context) => AlertDialog(
                    title: Text(
                      _original == null
                          ? 'Discard this dream?'
                          : 'Discard your changes?',
                    ),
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

  void _toggleTag(String tagId) {
    setState(() {
      if (_tags.contains(tagId)) {
        _tags.remove(tagId);
      } else if (_tags.length >= maxTags) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can add up to $maxTags tags')),
        );
      } else {
        _tags.add(tagId);
      }
    });
  }

  Future<void> _pickPhoto() async {
    setState(() => _picking = true);
    try {
      final path = await ImagePickerHelper.pickImage(
        context,
        warnIfTooLarge:
            !context.read<AuthProvider>().isAnonymous && !_deviceOnly,
      );
      if (path != null && mounted) setState(() => _image = path);
    } finally {
      // The page can be closed while the picker is open.
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    // Read before leaving: the page is gone once it pops.
    final viewModel = context.read<BucketListViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final auth = context.read<AuthProvider>();
    final isAnonymous = auth.isAnonymous;

    final price = AmountField.parse(_priceController.text);
    final unit = _unit;
    if (price != null && unit != null && isCurrencyCode(unit)) {
      // The last currency used becomes the default for new dreams. Not
      // awaited: a failed preference write only loses the remembered default.
      unawaited(
        PreferencesService.getInstance()
            .then((prefs) => prefs.setDefaultCurrency(unit))
            .catchError((_) {}),
      );
    }
    final title = _titleController.text.trim();
    final notes = _notesController.text.trim();
    // Sharing needs a backed-up dream, so turning it on also ends device-only.
    final deviceOnly = !isAnonymous && _deviceOnly && !_shareable;
    final shareable = _shareable && !deviceOnly && !isAnonymous;

    final original = _original;
    Navigator.pop(context);
    try {
      if (original == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Adding dream...'),
            duration: Duration(seconds: 1),
          ),
        );
        await viewModel.addBucketListItem(
          BucketListItem(
            userId: auth.userId,
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            item: title,
            price: price,
            unit: price == null ? null : unit,
            image: _image,
            details: notes.isEmpty ? null : notes,
            shareable: shareable,
            localOnly: deviceOnly,
            tags: List<String>.from(_tags),
          ).withCompletion(_reached),
        );
      } else {
        await _saveEdit(
          viewModel,
          messenger,
          original,
          isAnonymous: isAnonymous,
          deviceOnly: deviceOnly,
          updated: original
              .copyWith(
                item: title,
                price: price,
                clearPrice: price == null,
                unit: price == null ? null : unit,
                clearUnit: price == null,
                image: _image,
                clearImage: _image == null,
                details: notes.isEmpty ? null : notes,
                clearDetails: notes.isEmpty,
                shareable: shareable,
                tags: List<String>.from(_tags),
              )
              .withCompletion(_reached),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not save the dream: $e'),
          backgroundColor: errorColor,
        ),
      );
    }
  }

  /// The content edit is saved even if the backup switch fails, so the
  /// user's text is never lost.
  Future<void> _saveEdit(
    BucketListViewModel viewModel,
    ScaffoldMessengerState messenger,
    BucketListItem original, {
    required bool isAnonymous,
    required bool deviceOnly,
    required BucketListItem updated,
  }) async {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Saving changes...'),
        duration: Duration(seconds: 1),
      ),
    );
    var backupSwitchFailed = false;
    if (!isAnonymous && deviceOnly != original.localOnly) {
      try {
        final stored = await viewModel.setDeviceOnly(original, deviceOnly);
        // Going device-only saves a cloud photo locally; keep that path
        // unless the user picked a different photo.
        if (updated.image == original.image && stored.image != null) {
          updated = updated.copyWith(image: stored.image);
        }
      } catch (_) {
        backupSwitchFailed = true;
      }
    }
    await viewModel.updateBucketListItem(updated);
    if (backupSwitchFailed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Saved, but the backup setting could not change.'),
        ),
      );
    } else if (original.localOnly && !deviceOnly && !isAnonymous) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            updated.shareable
                ? 'This dream is now backed up so others can see it.'
                : 'This dream is now backed up.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    final isAnonymous = context.watch<AuthProvider>().isAnonymous;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_original == null ? 'New dream' : 'Edit dream'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CustomTextFormField(
                    controller: _titleController,
                    labelText: 'What do you want to do?',
                    prefixIcon: Icons.star_outline,
                    maxLength: maxTitleLength,
                    validator:
                        (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Please enter your dream'
                                : null,
                  ),
                  const SizedBox(height: 12),
                  CustomTextFormField(
                    controller: _notesController,
                    labelText: 'Notes',
                    prefixIcon: Icons.notes_outlined,
                    maxLines: 3,
                    maxLength: maxDetailsLength,
                    alignLabelWithHint: true,
                  ),
                  const SizedBox(height: 12),
                  AmountField(
                    controller: _priceController,
                    unit: _unit ?? PreferencesService.defaultCurrency,
                    onUnitChanged: (unit) => setState(() => _unit = unit),
                  ),
                  const SizedBox(height: 20),
                  Text('Tags', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tagId in TagConstants.allTagIds)
                        OptimizedFilterChip(
                          key: ValueKey(tagId),
                          tagId: tagId,
                          isSelected: _tags.contains(tagId),
                          onSelected: (_) => _toggleTag(tagId),
                          textColor: theme.colorScheme.onSurface,
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _buildPhoto(p),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Already reached'),
                    value: _reached,
                    onChanged: (v) => setState(() => _reached = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Share with friends'),
                    subtitle: Text(
                      isAnonymous
                          ? 'Sign in with an account to share'
                          : 'Anyone with your share code can see this dream, '
                              'including its photo.',
                    ),
                    value: _shareable && !isAnonymous,
                    onChanged:
                        isAnonymous
                            ? null
                            : (v) => setState(() {
                              _shareable = v;
                              if (v) _deviceOnly = false;
                            }),
                  ),
                  if (!isAnonymous)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Keep on this device only'),
                      subtitle: const Text('Not backed up or shareable'),
                      value: _deviceOnly,
                      onChanged:
                          (v) => setState(() {
                            _deviceOnly = v;
                            if (v) _shareable = false;
                          }),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _saving || _picking ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: const Text('Save dream'),
                  ),
                  const SizedBox(height: 24),
                  const MediumRectangleAdWidget(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoto(DreamPalette p) {
    final image = _image;
    if (image == null) {
      return OutlinedButton.icon(
        onPressed: _picking ? null : _pickPhoto,
        icon:
            _picking
                ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                : const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add a photo'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.inputRadius),
          child: UniversalImage(
            imagePath: image,
            width: double.infinity,
            height: 160,
            fit: BoxFit.cover,
            placeholder: ColoredBox(color: p.mist),
            errorWidget: ColoredBox(color: p.mist),
          ),
        ),
        Row(
          children: [
            TextButton.icon(
              onPressed: _picking ? null : _pickPhoto,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Change photo'),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => setState(() => _image = null),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove photo'),
            ),
          ],
        ),
      ],
    );
  }
}
