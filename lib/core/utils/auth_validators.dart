import '../models/models.dart';

enum PasswordStrengthLevel { weak, fair, good, strong }

class PasswordStrength {
  final PasswordStrengthLevel level;
  final String label;
  final String? hint;

  const PasswordStrength({
    required this.level,
    required this.label,
    this.hint,
  });

  double get progress => switch (level) {
        PasswordStrengthLevel.weak => 0.25,
        PasswordStrengthLevel.fair => 0.5,
        PasswordStrengthLevel.good => 0.75,
        PasswordStrengthLevel.strong => 1.0,
      };
}

class EmailClassificationResult {
  final bool isValid;
  final String? normalizedEmail;
  final PersonKind? kind;
  final String? regNo;
  final String? session;
  final String? deptCode;
  final String? errorCode;
  final String? errorMessage;

  const EmailClassificationResult._({
    required this.isValid,
    this.normalizedEmail,
    this.kind,
    this.regNo,
    this.session,
    this.deptCode,
    this.errorCode,
    this.errorMessage,
  });

  const EmailClassificationResult.valid({
    required String normalizedEmail,
    required PersonKind kind,
    String? regNo,
    String? session,
    String? deptCode,
  }) : this._(
          isValid: true,
          normalizedEmail: normalizedEmail,
          kind: kind,
          regNo: regNo,
          session: session,
          deptCode: deptCode,
        );

  const EmailClassificationResult.invalid({
    required String code,
    required String message,
  }) : this._(
          isValid: false,
          errorCode: code,
          errorMessage: message,
        );
}

/// Client-side mirror of `server/src/lib/identity.ts` (`SPEC.md` Section 4.1–4.2)
/// for immediate UX validation before hitting `/api/v1/auth/*`.
class AuthValidators {
  AuthValidators._();

  static final RegExp _whitespaceRegex = RegExp(r'\s');
  static final RegExp _generalEmailRegex =
      RegExp(r'^[a-z0-9._-]+@[a-z0-9.-]+\.[a-z]{2,}$');
  static final RegExp _otpRegex = RegExp(r'^\d{6}$');
  static final RegExp _upperRegex = RegExp(r'[A-Z]');
  static final RegExp _lowerRegex = RegExp(r'[a-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');
  static final RegExp _symbolRegex = RegExp(r'[^a-zA-Z0-9\s]');

  static const Set<String> _commonPasswords = {
    'password123',
    'password1234',
    '1234567890',
    '12345678901',
    'qwerty1234',
    'qwertyuiop',
    'admin12345',
    'welcome123',
    'letmein123',
    'iloveyou12',
    'sustswe123',
    'swe@sust123',
    'aaaaaaaaaa',
  };

  /// Normalizes raw email input (`trim` + `toLowerCase`).
  /// Returns `null` if empty, > 254 chars, contains whitespace, or contains `+`.
  static String? normalizeEmail(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty || normalized.length > 254) return null;
    if (_whitespaceRegex.hasMatch(normalized)) return null;
    if (normalized.contains('+')) return null;
    return normalized;
  }

  /// Authoritative institutional classification mirroring `identity.ts`.
  static EmailClassificationResult classifyEmail(
    String raw, [
    PublicSettings settings = const PublicSettings.defaults(),
    int? currentYearOverride,
  ]) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return const EmailClassificationResult.invalid(
        code: 'empty_email',
        message: 'Enter your email address.',
      );
    }
    if (trimmed.length > 254) {
      return const EmailClassificationResult.invalid(
        code: 'invalid_email',
        message: 'Email address is too long.',
      );
    }
    if (_whitespaceRegex.hasMatch(trimmed)) {
      return const EmailClassificationResult.invalid(
        code: 'invalid_email',
        message: 'Email address cannot contain spaces.',
      );
    }
    if (trimmed.contains('+')) {
      return const EmailClassificationResult.invalid(
        code: 'plus_address_disallowed',
        message: 'Email aliases with "+" are not permitted.',
      );
    }

    final currentYear = currentYearOverride ?? DateTime.now().year;
    final studentDomain = settings.studentEmailDomain.toLowerCase();
    final facultyDomain = settings.facultyEmailDomain.toLowerCase();

    if (trimmed.endsWith('@$studentDomain')) {
      final studentRegex = RegExp(
        '^(\\d{4})(\\d{3})(\\d{3})@${RegExp.escape(studentDomain)}\$',
      );
      final match = studentRegex.firstMatch(trimmed);
      if (match == null) {
        return EmailClassificationResult.invalid(
          code: 'invalid_student_email',
          message:
              'Student email must follow YYYY${settings.studentDeptCode}RRR@$studentDomain.',
        );
      }
      final yearStr = match.group(1)!;
      final deptStr = match.group(2)!;
      final rollStr = match.group(3)!;
      final year = int.parse(yearStr);
      final roll = int.parse(rollStr);

      if (deptStr != settings.studentDeptCode) {
        return EmailClassificationResult.invalid(
          code: 'invalid_student_email',
          message:
              'Only SWE department code ${settings.studentDeptCode} is allowed.',
        );
      }
      if (year < settings.minSessionYear || year > currentYear) {
        return EmailClassificationResult.invalid(
          code: 'invalid_student_email',
          message:
              'Batch year must be between ${settings.minSessionYear} and $currentYear.',
        );
      }
      if (roll < settings.rollMin || roll > settings.rollMax) {
        return EmailClassificationResult.invalid(
          code: 'invalid_student_email',
          message:
              'Roll number must be between ${settings.rollMin.toString().padLeft(3, '0')} and ${settings.rollMax.toString().padLeft(3, '0')}.',
        );
      }

      final regNo = '$yearStr$deptStr$rollStr';
      final session =
          '$yearStr-${((year + 1) % 100).toString().padLeft(2, '0')}';
      return EmailClassificationResult.valid(
        normalizedEmail: trimmed,
        kind: PersonKind.student,
        regNo: regNo,
        session: session,
      );
    }

    if (trimmed.endsWith('@$facultyDomain')) {
      final facultyRegex = RegExp(
        '^([a-z][a-z0-9._-]{1,39})-([a-z]{2,10})@${RegExp.escape(facultyDomain)}\$',
      );
      final match = facultyRegex.firstMatch(trimmed);
      if (match == null) {
        return EmailClassificationResult.invalid(
          code: 'invalid_faculty_email',
          message:
              'Faculty email must follow name-dept@$facultyDomain (e.g. name-swe@$facultyDomain).',
        );
      }
      final dept = match.group(2)!.toLowerCase();
      final allowedDepts =
          settings.facultyDeptCodes.map((e) => e.toLowerCase()).toSet();
      if (!allowedDepts.contains(dept)) {
        return EmailClassificationResult.invalid(
          code: 'invalid_faculty_email',
          message:
              'Faculty department "$dept" is not enabled. Allowed: ${allowedDepts.join(', ')}.',
        );
      }
      return EmailClassificationResult.valid(
        normalizedEmail: trimmed,
        kind: PersonKind.faculty,
        deptCode: dept,
      );
    }

    if (!_generalEmailRegex.hasMatch(trimmed)) {
      return const EmailClassificationResult.invalid(
        code: 'invalid_email',
        message: 'Enter a valid email address.',
      );
    }

    return EmailClassificationResult.valid(
      normalizedEmail: trimmed,
      kind: PersonKind.alumni,
    );
  }

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your full name.';
    if (trimmed.length < 2) return 'Name must be at least 2 characters.';
    return null;
  }

  static String? validateEmail(
    String? value, [
    PublicSettings settings = const PublicSettings.defaults(),
  ]) {
    final result = classifyEmail(value ?? '', settings);
    return result.isValid ? null : result.errorMessage;
  }

  static String? validateRegNo(
    String? value, [
    PublicSettings settings = const PublicSettings.defaults(),
    int? currentYearOverride,
  ]) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your 10-digit registration number.';
    final match = RegExp(r'^(\d{4})(\d{3})(\d{3})$').firstMatch(trimmed);
    if (match == null) {
      return 'Registration number must be 10 digits (YYYY${settings.studentDeptCode}RRR).';
    }
    final year = int.parse(match.group(1)!);
    final dept = match.group(2)!;
    final roll = int.parse(match.group(3)!);
    final currentYear = currentYearOverride ?? DateTime.now().year;

    if (dept != settings.studentDeptCode) {
      return 'Department code must be ${settings.studentDeptCode}.';
    }
    if (year < settings.minSessionYear || year > currentYear) {
      return 'Batch year must be between ${settings.minSessionYear} and $currentYear.';
    }
    if (roll < settings.rollMin || roll > settings.rollMax) {
      return 'Roll must be between ${settings.rollMin.toString().padLeft(3, '0')} and ${settings.rollMax.toString().padLeft(3, '0')}.';
    }
    return null;
  }

  static String? deriveSessionFromRegNo(String regNo) {
    final trimmed = regNo.trim();
    if (trimmed.length < 4) return null;
    final year = int.tryParse(trimmed.substring(0, 4));
    if (year == null) return null;
    return '$year-${((year + 1) % 100).toString().padLeft(2, '0')}';
  }

  static String? validateNewPassword(
    String? value, {
    String? email,
    String? name,
  }) {
    final v = value ?? '';
    if (v.length < 10) {
      return 'Password must be at least 10 characters.';
    }
    if (v.length > 128) {
      return 'Password must be 128 characters or fewer.';
    }
    final lower = v.toLowerCase();
    if (_commonPasswords.contains(lower)) {
      return 'This password is too common. Choose a stronger one.';
    }
    if (email != null && email.contains('@')) {
      final local = email.split('@').first.trim().toLowerCase();
      if (local.length >= 4 && lower.contains(local)) {
        return 'Password should not contain your email address.';
      }
    }
    if (name != null) {
      final words = name
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.length >= 4);
      for (final w in words) {
        if (lower.contains(w)) {
          return 'Password should not contain your name.';
        }
      }
    }
    final classes = [
      _upperRegex.hasMatch(v),
      _lowerRegex.hasMatch(v),
      _digitRegex.hasMatch(v),
      _symbolRegex.hasMatch(v),
    ].where((b) => b).length;
    if (classes < 3 && v.length < 14) {
      return 'Use at least 10 characters mixing uppercase, lowercase, numbers, or symbols.';
    }
    return null;
  }

  static PasswordStrength passwordStrengthFeedback(
    String password, {
    String? email,
    String? name,
  }) {
    if (password.isEmpty) {
      return const PasswordStrength(
        level: PasswordStrengthLevel.weak,
        label: 'Too short',
        hint: 'Use 10–128 characters with mixed character types or a passphrase.',
      );
    }
    final validation = validateNewPassword(password, email: email, name: name);
    final classes = [
      _upperRegex.hasMatch(password),
      _lowerRegex.hasMatch(password),
      _digitRegex.hasMatch(password),
      _symbolRegex.hasMatch(password),
    ].where((b) => b).length;

    if (password.length < 10 || validation != null) {
      return PasswordStrength(
        level: PasswordStrengthLevel.weak,
        label: 'Weak',
        hint: validation ?? 'Must be at least 10 characters.',
      );
    }
    if (password.length >= 14 && classes >= 3) {
      return const PasswordStrength(
        level: PasswordStrengthLevel.strong,
        label: 'Strong',
      );
    }
    if (password.length >= 12 || classes >= 4) {
      return const PasswordStrength(
        level: PasswordStrengthLevel.good,
        label: 'Good',
      );
    }
    return const PasswordStrength(
      level: PasswordStrengthLevel.fair,
      label: 'Fair',
      hint: 'Add more length or symbols to strengthen further.',
    );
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

  static String? validateOtp(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!_otpRegex.hasMatch(trimmed)) {
      return 'Enter the 6-digit verification code.';
    }
    return null;
  }

  static String? validateOptionalHttpsUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'URL must start with https://';
    }
    return null;
  }
}
