/// Cheap shape check only; Firebase Auth is the real email validator.
bool isPlausibleEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());
