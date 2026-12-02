import 'package:flutter/material.dart';

import '../services/preferences_service.dart';

/// Switch for backing up photos. The legacy `photo_consent` (given when only
/// shared dreams' photos could upload) counts as ON, so it stays revocable.
class PhotoBackupTile extends StatefulWidget {
  /// Called after a consent change so the caller can start a background sync.
  final VoidCallback onChanged;

  const PhotoBackupTile({super.key, required this.onChanged});

  @override
  State<PhotoBackupTile> createState() => _PhotoBackupTileState();
}

class _PhotoBackupTileState extends State<PhotoBackupTile> {
  PreferencesService? _prefs;
  bool _backup = false;
  bool _legacy = false;

  @override
  void initState() {
    super.initState();
    PreferencesService.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _backup = prefs.getPhotoBackupConsent();
        _legacy = prefs.getPhotoConsent();
      });
    });
  }

  Future<bool> _confirm() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Back up photos?'),
            content: const SingleChildScrollView(
              child: Text(
                'Photos of dreams that are backed up — private and shared — are stored in the app\'s cloud database (Firebase). People you share with can see photos of shared dreams. Device-only dreams always keep their photos on this device. Turning this off removes photos of private dreams from the cloud the next time they sync.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Back up photos'),
              ),
            ],
          ),
    );
    return agreed == true;
  }

  Future<void> _set(bool value) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (value && !await _confirm()) return;
    await prefs.setPhotoBackupConsent(value);
    if (!value) await prefs.setPhotoConsent(false);
    if (!mounted) return;
    setState(() {
      _backup = value;
      if (!value) _legacy = false;
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final sharedOnly = _legacy && !_backup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.photo_library_outlined),
          title: const Text('Back up photos'),
          subtitle: const Text(
            'Photos of your backed-up dreams are stored in the app\'s cloud database. Device-only dreams keep photos on this device.',
            style: TextStyle(fontSize: 12),
          ),
          value: _backup || _legacy,
          onChanged: _prefs == null ? null : _set,
        ),
        if (sharedOnly)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  'Only photos of shared dreams are backed up.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _set(true),
                  child: const Text('Include private dreams'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
