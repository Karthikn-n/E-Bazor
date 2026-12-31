import 'package:Ebozor/utils/constant.dart';
import 'package:country_picker/country_picker.dart';

/// Parsed representation of an international phone number.
class ParsedPhoneNumber {
  final String countryCode;
  final String nationalNumber;
  final String flagEmoji;

  const ParsedPhoneNumber({
    required this.countryCode,
    required this.nationalNumber,
    required this.flagEmoji,
  });

  String get fullNumber => '$countryCode$nationalNumber';
}

/// Utilities for E.164 parsing, normalization, and safe dialing.
class PhoneNumberHelper {
  PhoneNumberHelper._();

  static List<Country>? _cachedCountriesByDialLength;

  static List<Country> _countriesSortedByDialLength() {
    if (_cachedCountriesByDialLength != null) {
      return _cachedCountriesByDialLength!;
    }
    final countries = List<Country>.from(CountryService().getAll());
    countries.sort(
      (a, b) => b.phoneCode.length.compareTo(a.phoneCode.length),
    );
    _cachedCountriesByDialLength = countries;
    return countries;
  }

  static String get defaultCountryCode {
    final digits =
        Constant.defaultCountryCode.replaceAll(RegExp(r'[^0-9]'), '');
    return '+${digits.isEmpty ? '992' : digits}';
  }

  static String flagForDialCode(String dialCode) {
    final cleanCode = dialCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanCode.isEmpty) return '🇹🇯';
    for (final country in _countriesSortedByDialLength()) {
      if (country.phoneCode == cleanCode) {
        return country.flagEmoji;
      }
    }
    return '🌐';
  }

  /// Ensures a dial code starts with `+` and contains only digits after `+`.
  static String normalizeDialCode(String? dialCode) {
    final digits = (dialCode ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return defaultCountryCode;
    return '+$digits';
  }

  /// Splits any E.164 or local phone string into country code, local number,
  /// and flag emoji without naive substring slicing.
  static ParsedPhoneNumber parse(
    String raw, {
    String? fallbackCountryCode,
  }) {
    final fallbackCode = normalizeDialCode(fallbackCountryCode);
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return ParsedPhoneNumber(
        countryCode: fallbackCode,
        nationalNumber: '',
        flagEmoji: flagForDialCode(fallbackCode),
      );
    }

    final compact = trimmed.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (compact.startsWith('+')) {
      final digits = compact.substring(1).replaceAll(RegExp(r'[^0-9]'), '');
      for (final country in _countriesSortedByDialLength()) {
        if (digits.startsWith(country.phoneCode) &&
            digits.length > country.phoneCode.length) {
          return ParsedPhoneNumber(
            countryCode: '+${country.phoneCode}',
            nationalNumber: digits.substring(country.phoneCode.length),
            flagEmoji: country.flagEmoji,
          );
        }
      }
    }

    final national = normalizeLocalNumber(trimmed, fallbackCode);
    return ParsedPhoneNumber(
      countryCode: fallbackCode,
      nationalNumber: national,
      flagEmoji: flagForDialCode(fallbackCode),
    );
  }

  /// Normalizes pasted or typed input to national digits only, stripping
  /// whitespace, formatting characters, leading `00`, and duplicated dial code.
  static String normalizeLocalNumber(String raw, String countryCode) {
    final codeDigits = normalizeDialCode(countryCode).substring(1);
    final trimmed = raw.trim();
    var digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');

    if (trimmed.startsWith('00') && digits.startsWith('00')) {
      digits = digits.substring(2);
    }

    // Strip duplicated leading country code when the user pastes a full E.164
    // number into the local-number input.
    if (codeDigits.isNotEmpty &&
        digits.startsWith(codeDigits) &&
        digits.length > codeDigits.length + 4) {
      digits = digits.substring(codeDigits.length);
    }

    return digits;
  }

  /// Validates and sanitizes a phone number for use in a `tel:` URI.
  /// Returns `null` when the number is empty or outside plausible E.164 bounds.
  static String? sanitizeDialNumber(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7 || digits.length > 15) {
      return null;
    }

    return hasPlus ? '+$digits' : digits;
  }
}
