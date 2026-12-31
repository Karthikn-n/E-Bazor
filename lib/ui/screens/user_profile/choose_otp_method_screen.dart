import 'package:Ebozor/app/routes.dart';
import 'package:Ebozor/data/repositories/seller/seller_verification_field_repository.dart';
import 'package:Ebozor/ui/screens/widgets/animated_routes/blur_page_route.dart';
import 'package:Ebozor/ui/theme/theme.dart';
import 'package:Ebozor/utils/ApiService/api.dart';
import 'package:Ebozor/utils/LocalStoreage/hive_utils.dart';
import 'package:Ebozor/utils/app_icon.dart';
import 'package:Ebozor/utils/extensions/extensions.dart';
import 'package:Ebozor/utils/helper_utils.dart';
import 'package:Ebozor/utils/phone_number_helper.dart';
import 'package:Ebozor/utils/ui_utils.dart';
import 'package:Ebozor/utils/validator.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ChooseOtpMethodScreen extends StatefulWidget {
  final String phoneNumber;
  final String verificationPurpose;
  final bool isFromSellerVerification;
  final VoidCallback? onVerified;

  const ChooseOtpMethodScreen({
    super.key,
    required this.phoneNumber,
    this.verificationPurpose = 'updatePhone',
    this.isFromSellerVerification = false,
    this.onVerified,
  });

  static Route route(RouteSettings routeSettings) {
    final args = routeSettings.arguments as Map?;
    final purpose =
        (args?['verificationPurpose'] as String?) ?? 'updatePhone';
    final isSeller = (args?['isFromSellerVerification'] as bool?) ??
        (purpose == 'sellerVerification');

    return BlurredRouter(
      builder: (_) => ChooseOtpMethodScreen(
        phoneNumber: (args?['phoneNumber'] as String?) ?? '',
        verificationPurpose: purpose,
        isFromSellerVerification: isSeller,
        onVerified: args?['onVerified'] as VoidCallback?,
      ),
    );
  }

  @override
  State<ChooseOtpMethodScreen> createState() => _ChooseOtpMethodScreenState();
}

class _ChooseOtpMethodScreenState extends State<ChooseOtpMethodScreen> {
  final SellerVerificationFieldRepository _verificationRepo =
      SellerVerificationFieldRepository();
  late final TextEditingController _phoneController;
  late String _countryCode;
  late String _flagEmoji;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _initPhone();
  }

  void _initPhone() {
    final user = HiveUtils.getUserDetails();
    String initial = widget.phoneNumber.trim();
    if (initial.isEmpty) {
      initial = user.mobile?.trim() ?? '';
    }

    final savedCode = user.countryCode?.trim().isNotEmpty == true
        ? user.countryCode
        : HiveUtils.getCountryCode();
    final parsed = PhoneNumberHelper.parse(
      initial,
      fallbackCountryCode: savedCode,
    );

    _countryCode = parsed.countryCode;
    _flagEmoji = parsed.flagEmoji;
    _phoneController = TextEditingController(text: parsed.nationalNumber);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  String get _localPhoneNumber => PhoneNumberHelper.normalizeLocalNumber(
        _phoneController.text,
        _countryCode,
      );

  String get _fullPhoneNumber => '$_countryCode$_localPhoneNumber';

  void _selectCountry() {
    showCountryPicker(
      context: context,
      showPhoneCode: true,
      favorite: const <String>[
        'TJ',
        'RU',
        'UZ',
        'KZ',
        'KG',
        'AE',
        'IN',
        'TR',
        'GB',
        'US',
      ],
      countryListTheme: CountryListThemeData(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        backgroundColor: context.color.secondaryColor,
        textStyle: TextStyle(color: context.color.textDefaultColor),
      ),
      onSelect: (country) {
        setState(() {
          _countryCode = '+${country.phoneCode}';
          _flagEmoji = country.flagEmoji;
        });
      },
    );
  }

  Future<void> _sendPhoneOtp() async {
    final raw = _phoneController.text.trim();
    final parsed = raw.startsWith('+')
        ? PhoneNumberHelper.parse(raw, fallbackCountryCode: _countryCode)
        : null;
    if (parsed != null && parsed.nationalNumber.isNotEmpty) {
      setState(() {
        _countryCode = parsed.countryCode;
        _flagEmoji = parsed.flagEmoji;
        _phoneController.text = parsed.nationalNumber;
      });
    }

    final localNumber = _localPhoneNumber;
    final codeDigits = _countryCode.replaceAll(RegExp(r'[^0-9]'), '');
    final isValidLength = localNumber.length >= 6 && localNumber.length <= 15;
    final isValidNumber = isValidLength &&
        (Validator.isValidPhoneNumber(localNumber, codeDigits) ||
            (localNumber.length >= 7 && _countryCode != '+992') ||
            (_countryCode == '+992' && localNumber.length == 9));

    if (!isValidNumber) {
      HelperUtils.showSnackBarMessage(
        context,
        'Please enter a valid phone number',
        type: MessageType.warning,
      );
      return;
    }

    final targetPhone = _fullPhoneNumber;
    setState(() => _isLoading = true);

    try {
      final result = await _verificationRepo.sendPhoneOtp(
        phoneNumber: localNumber,
        countryCode: _countryCode,
      );
      if (!mounted) return;
      setState(() => _isLoading = false);

      HelperUtils.showSnackBarMessage(
        context,
        result.message,
        type: MessageType.success,
      );

      final verified = await Navigator.pushNamed(
        context,
        Routes.confirmPhoneNumberScreen,
        arguments: {
          'phoneNumber': targetPhone,
          'localPhoneNumber': localNumber,
          'countryCode': _countryCode,
          'resendCooldownSeconds': result.resendCooldownSeconds,
          'expiresInSeconds': result.expiresInSeconds,
          'channel': result.channel,
          'verificationPurpose': widget.verificationPurpose,
          'isFromSellerVerification': widget.isFromSellerVerification,
          'onVerified': widget.onVerified,
        },
      );

      if (mounted && verified == true) {
        if (widget.isFromSellerVerification) {
          Navigator.pushReplacementNamed(
            context,
            Routes.sellerVerificationScreen,
            arguments: {'isResubmitted': false},
          );
        } else {
          Navigator.pop(context, true);
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      final isDisabled =
          e.code?.toString().toUpperCase() == 'ALIF_SMS_DISABLED';
      HelperUtils.showSnackBarMessage(
        context,
        e.errorMessage?.toString().isNotEmpty == true
            ? e.errorMessage.toString()
            : (isDisabled
                ? 'SMS verification is temporarily unavailable'
                : 'Could not send SMS verification code'),
        type: isDisabled ? MessageType.warning : MessageType.error,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _isLoading = false);
        HelperUtils.showSnackBarMessage(
          context,
          'Error sending SMS OTP: $error',
          type: MessageType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: UiUtils.getSystemUiOverlayStyle(
        context: context,
        statusBarColor: context.color.secondaryColor,
      ),
      child: Scaffold(
        backgroundColor: context.color.secondaryColor,
        appBar: AppBar(
          backgroundColor: context.color.secondaryColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.close, color: context.color.textDefaultColor),
            onPressed: () => Navigator.pop(context),
          ),
          centerTitle: true,
          title: Text(
            'Confirm Phone Number',
            style: TextStyle(
              color: context.color.textDefaultColor,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(
              children: [
                UiUtils.getSvg(AppIcons.safety, width: 120, height: 120),
                const SizedBox(height: 20),
                Text(
                  'Safety first',
                  style: TextStyle(
                    color: context.color.textDefaultColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'To keep everyone safe on Ebozor, only phone-verified users can connect with sellers and get verified.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.color.textLightColor,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 28),

                // Phone Input Tile
                Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: context.color.backgroundColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: context.color.borderColor.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: _selectCountry,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              Text(_flagEmoji,
                                  style: const TextStyle(fontSize: 16)),
                              const SizedBox(width: 4),
                              Text(
                                _countryCode,
                                style: TextStyle(
                                  color: context.color.textDefaultColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: context.color.textLightColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        height: 28,
                        width: 1,
                        color: context.color.borderColor,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          style: TextStyle(
                            fontSize: 15,
                            color: context.color.textDefaultColor,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9+\s\-()]'),
                            ),
                          ],
                          decoration: InputDecoration(
                            hintText: _countryCode == '+992'
                                ? '90 123 4567'
                                : 'Enter mobile number',
                            hintStyle: TextStyle(
                              color: context.color.textLightColor
                                  .withValues(alpha: 0.7),
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 26),

                // Send Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _sendPhoneOtp,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.color.territoryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: context.color.textLightColor
                          .withValues(alpha: 0.15),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Send verification code',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 28),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text(
                      'Need help? Please contact our ',
                      style: TextStyle(
                        color: context.color.textLightColor,
                        fontSize: 12.5,
                      ),
                    ),
                    InkWell(
                      onTap: () =>
                          Navigator.pushNamed(context, Routes.contactUs),
                      child: const Text(
                        'Customer Support',
                        style: TextStyle(
                          color: Color(0xFF2563EB),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
