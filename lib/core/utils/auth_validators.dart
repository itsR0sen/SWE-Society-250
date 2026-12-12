/// Input validation helpers for authentication forms.
class AuthValidators {
  AuthValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
  );
  static final RegExp _upperRegex = RegExp(r'[A-Z]');
  static final RegExp _lowerRegex = RegExp(r'[a-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your full name.';
    if (trimmed.length < 2) return 'Name must be at least 2 characters.';
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your email address.';
    if (!_emailRegex.hasMatch(trimmed)) return 'Enter a valid email address.';
    return null;
  }

  /// Enforces a strong password policy for registration and password changes:
  /// at least 8 characters with uppercase, lowercase, and a number.
  static String? validateNewPassword(String? value) {
    final v = value ?? '';
    if (v.length < 8) return 'Password must be at least 8 characters.';
    if (!_upperRegex.hasMatch(v)) {
      return 'Include at least one uppercase letter.';
    }
    if (!_lowerRegex.hasMatch(v)) {
      return 'Include at least one lowercase letter.';
    }
    if (!_digitRegex.hasMatch(v)) {
      return 'Include at least one number.';
    }
    return null;
  }

  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password.';
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Confirm your password.';
    if (value != password) return 'Passwords do not match.';
    return null;
  }

  static bool isSustStudentEmail(String email) =>
      email.trim().toLowerCase().endsWith('@student.sust.edu');
}
