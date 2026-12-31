import 'dart:async';
import 'package:Ebozor/app/routes.dart';
import 'package:Ebozor/data/cubits/seller/fetch_verification_request_cubit.dart';
import 'package:Ebozor/data/cubits/system/user_details.dart';
import 'package:Ebozor/data/repositories/job_repository.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_autofill/sms_autofill.dart';

class ConfirmPhoneNumberScreen extends StatefulWidget {
  final String phoneNumber;
  final String? localPhoneNumber;
  final String? countryCode;
  final String verificationId;
  final int? resendToken;
  final int resendCooldownSeconds;
  final int expiresInSeconds;
  final String channel;
  final String verificationPurpose;
  final bool isFromSellerVerification;
  final VoidCallback? onVerified;

  const ConfirmPhoneNumberScreen({
    super.key,
    required this.phoneNumber,
    this.localPhoneNumber,
    this.countryCode,
    this.verificationId = '',
    this.resendToken,
    this.resendCooldownSeconds = 60,
    this.expiresInSeconds = 300,
    this.channel = 'phone',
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
      builder: (_) => ConfirmPhoneNumberScreen(
        phoneNumber: (args?['phoneNumber'] as String?) ?? '',
        localPhoneNumber: args?['localPhoneNumber'] as String?,
        countryCode: args?['countryCode'] as String?,
        verificationId:
            (args?['verificationId'] ?? args?['sid'] ?? '') as String,
        resendToken: args?['resendToken'] as int?,
        resendCooldownSeconds:
            int.tryParse(args?['resendCooldownSeconds']?.toString() ?? '') ??
                60,
        expiresInSeconds:
            int.tryParse(args?['expiresInSeconds']?.toString() ?? '') ?? 300,
        channel: (args?['channel'] as String?) ?? 'phone',
        verificationPurpose: purpose,
        isFromSellerVerification: isSeller,
        onVerified: args?['onVerified'] as VoidCallback?,
      ),
    );
  }

  @override
  State<ConfirmPhoneNumberScreen> createState() =>
      _ConfirmPhoneNumberScreenState();
}

class _ConfirmPhoneNumberScreenState extends State<ConfirmPhoneNumberScreen>
    with CodeAutoFill {
  String _otpCode = '';
  late final String _countryCode;
  late final String _localPhoneNumber;
  Timer? _timer;
  late int _countdownSeconds;
  bool _isVerifying = false;
  bool _isResending = false;
  final JobRepository _jobRepository = JobRepository();
  final SellerVerificationFieldRepository _verificationRepo =
      SellerVerificationFieldRepository();

  String get _displayPhoneNumber =>
      widget.phoneNumber.trim().isNotEmpty
          ? widget.phoneNumber.trim()
          : '$_countryCode$_localPhoneNumber';

  @override
  void codeUpdated() {
    if (code != null && code!.isNotEmpty) {
      setState(() {
        _otpCode = code!;
      });
      if (_otpCode.length == 6 && !_isVerifying) {
        _verifyOtp();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final parsed = PhoneNumberHelper.parse(
      widget.phoneNumber,
      fallbackCountryCode: widget.countryCode ?? HiveUtils.getCountryCode(),
    );
    _countryCode = widget.countryCode?.trim().isNotEmpty == true
        ? PhoneNumberHelper.normalizeDialCode(widget.countryCode)
        : parsed.countryCode;
    _localPhoneNumber = widget.localPhoneNumber?.trim().isNotEmpty == true
        ? PhoneNumberHelper.normalizeLocalNumber(
            widget.localPhoneNumber!,
            _countryCode,
          )
        : parsed.nationalNumber;
    _countdownSeconds =
        widget.resendCooldownSeconds > 0 ? widget.resendCooldownSeconds : 60;

    listenForCode();
    _startCountdown(_countdownSeconds);
  }

  @override
  void dispose() {
    cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown([int seconds = 60]) {
    setState(() => _countdownSeconds = seconds > 0 ? seconds : 60);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_countdownSeconds > 0) {
        setState(() => _countdownSeconds--);
      } else {
        t.cancel();
      }
    });
  }

  String _formatCountdown(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _resendOtp() async {
    if (_countdownSeconds > 0 || _isResending) return;

    setState(() => _isResending = true);
    try {
      final result = await _verificationRepo.sendPhoneOtp(
        phoneNumber: _localPhoneNumber,
        countryCode: _countryCode,
      );
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _otpCode = '';
      });
      listenForCode();
      _startCountdown(result.resendCooldownSeconds);
      HelperUtils.showSnackBarMessage(
        context,
        result.message,
        type: MessageType.success,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isResending = false);
      final isDisabled =
          e.code?.toString().toUpperCase() == 'ALIF_SMS_DISABLED';
      HelperUtils.showSnackBarMessage(
        context,
        e.errorMessage?.toString().isNotEmpty == true
            ? e.errorMessage.toString()
            : (isDisabled
                ? 'SMS verification is temporarily unavailable'
                : 'Could not resend SMS OTP'),
        type: isDisabled ? MessageType.warning : MessageType.error,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isResending = false);
        HelperUtils.showSnackBarMessage(
          context,
          'Error resending OTP: $e',
          type: MessageType.error,
        );
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (_isVerifying) return;
    final code = _otpCode.trim();
    if (code.length < 6) {
      HelperUtils.showSnackBarMessage(
        context,
        'Please enter the complete 6-digit verification code',
        type: MessageType.warning,
      );
      return;
    }

    setState(() => _isVerifying = true);

    try {
      // 1. Verify OTP via Alif SMS Gateway backend endpoint
      final result = await _verificationRepo.verifyPhoneOtp(
        phoneNumber: _localPhoneNumber,
        countryCode: _countryCode,
        otp: code,
      );

      // 2. Persist verified phone details locally and refresh user state
      await HiveUtils.setUserData({
        'mobile': result.mobile,
        'country_code': result.countryCode,
        'mobile_verify': result.mobileVerify,
      });

      if (mounted) {
        try {
          context.read<UserDetailsCubit>().fill(HiveUtils.getUserDetails());
        } catch (_) {}
      }

      try {
        await _jobRepository.saveUserDetail({
          'mobile': result.fullPhoneNumber,
        });
      } catch (err) {
        debugPrint('Notice: job profile sync after phone verification: $err');
      }

      if (mounted) {
        try {
          context
              .read<FetchVerificationRequestsCubit>()
              .fetchVerificationRequests();
        } catch (_) {}
      }

      widget.onVerified?.call();

      if (!mounted) return;

      HelperUtils.showSnackBarMessage(
        context,
        result.message,
        type: MessageType.success,
      );

      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        final isDisabled =
            e.code?.toString().toUpperCase() == 'ALIF_SMS_DISABLED';
        HelperUtils.showSnackBarMessage(
          context,
          e.errorMessage?.toString().isNotEmpty == true
              ? e.errorMessage.toString()
              : (isDisabled
                  ? 'SMS verification is temporarily unavailable'
                  : 'Invalid or expired verification code'),
          type: isDisabled ? MessageType.warning : MessageType.error,
        );
      }
    } catch (_) {
      if (mounted) {
        HelperUtils.showSnackBarMessage(
          context,
          'Invalid or expired verification code',
          type: MessageType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String timerText = _formatCountdown(_countdownSeconds);

    return AnnotatedRegion(
      value: UiUtils.getSystemUiOverlayStyle(
        context: context,
        statusBarColor: context.color.secondaryColor,
      ),
      child: Scaffold(
        backgroundColor: context.color.backgroundColor,
        appBar: AppBar(
          backgroundColor: context.color.secondaryColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: context.color.textDefaultColor,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          centerTitle: true,
          title: Text(
            'Confirm Phone Number',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: context.color.textDefaultColor,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding:
                const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 10),
                Center(
                  child:
                      UiUtils.getSvg(AppIcons.safety, width: 110, height: 110),
                ),
                const SizedBox(height: 20),
                Text(
                  "You're almost verified",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: context.color.textDefaultColor,
                  ),
                ),
                const SizedBox(height: 8),
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 13.5,
                      color: context.color.textLightColor,
                      height: 1.4,
                    ),
                    children: [
                      const TextSpan(text: 'Enter the 6-digit code sent to\n'),
                      TextSpan(
                        text: _displayPhoneNumber,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: context.color.textDefaultColor,
                        ),
                      ),
                      const TextSpan(text: ' via SMS'),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // PinFieldAutoFill: Supports multi-digit typing, pasting full OTP, and SMS auto-retrieval
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: PinFieldAutoFill(
                    currentCode: _otpCode,
                    codeLength: 6,
                    decoration: BoxLooseDecoration(
                      radius: const Radius.circular(10),
                      strokeWidth: 1.5,
                      strokeColorBuilder: PinListenColorBuilder(
                        context.color.territoryColor,
                        context.color.borderColor.withValues(alpha: 0.8),
                      ),
                      bgColorBuilder:
                          FixedColorBuilder(context.color.secondaryColor),
                      textStyle: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: context.color.textDefaultColor,
                      ),
                      gapSpace: 8,
                    ),
                    onCodeChanged: (val) {
                      _otpCode = val ?? '';
                      if (_otpCode.length == 6 && !_isVerifying) {
                        _verifyOtp();
                      }
                    },
                    onCodeSubmitted: (val) {
                      _otpCode = val;
                      if (_otpCode.length == 6 && !_isVerifying) {
                        _verifyOtp();
                      }
                    },
                  ),
                ),

                const SizedBox(height: 24),

                // Verify button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isVerifying ? null : _verifyOtp,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.color.territoryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          context.color.textLightColor.withValues(alpha: 0.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                    child: _isVerifying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Verify & Continue',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 20),

                // Resend Timer / Button
                if (_countdownSeconds > 0)
                  Text(
                    'Resend code in $timerText',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.color.textLightColor,
                    ),
                  )
                else
                  TextButton(
                    onPressed: _isResending ? null : _resendOtp,
                    child: _isResending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'Resend SMS Code',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: context.color.territoryColor,
                            ),
                          ),
                  ),

                const SizedBox(height: 28),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text(
                      "Didn't receive the code? Contact ",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.color.textLightColor,
                      ),
                    ),
                    InkWell(
                      onTap: () =>
                          Navigator.pushNamed(context, Routes.contactUs),
                      child: const Text(
                        'Support',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF2563EB),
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
