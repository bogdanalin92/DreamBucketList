final RegExp _shareCodePattern = RegExp(r'^[A-Za-z0-9_-]{20,128}$');

/// True if [raw] (after trimming) looks like a share code (a Firebase uid).
bool isValidShareCode(String? raw) =>
    raw != null && _shareCodePattern.hasMatch(raw.trim());

const String invalidShareCodeMessage = "That isn't a DreamBucket share code";
