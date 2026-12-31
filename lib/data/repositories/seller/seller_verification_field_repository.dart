import 'package:Ebozor/data/model/custom_field/custom_field_model.dart';
import 'package:Ebozor/data/model/verification_request_model.dart';
import 'package:Ebozor/utils/ApiService/api.dart';
import 'package:Ebozor/utils/LocalStoreage/hive_utils.dart';

class PhoneOtpSendResult {
  final String message;
  final String channel;
  final int resendCooldownSeconds;
  final int expiresInSeconds;

  const PhoneOtpSendResult({
    required this.message,
    required this.channel,
    required this.resendCooldownSeconds,
    required this.expiresInSeconds,
  });

  factory PhoneOtpSendResult.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map
        ? Map<String, dynamic>.from(response['data'] as Map)
        : <String, dynamic>{};
    return PhoneOtpSendResult(
      message: response['message']?.toString() ?? 'OTP sent to your phone',
      channel: data['channel']?.toString() ?? 'phone',
      resendCooldownSeconds:
          int.tryParse(data['resend_cooldown_seconds']?.toString() ?? '') ?? 60,
      expiresInSeconds:
          int.tryParse(data['expires_in_seconds']?.toString() ?? '') ?? 300,
    );
  }
}

class PhoneOtpVerifyResult {
  final String message;
  final String mobile;
  final String countryCode;
  final int mobileVerify;

  const PhoneOtpVerifyResult({
    required this.message,
    required this.mobile,
    required this.countryCode,
    required this.mobileVerify,
  });

  String get fullPhoneNumber {
    final cleanCode = countryCode.startsWith('+') ? countryCode : '+$countryCode';
    return '$cleanCode$mobile';
  }

  factory PhoneOtpVerifyResult.fromResponse(
    Map<String, dynamic> response, {
    required String fallbackMobile,
    required String fallbackCountryCode,
  }) {
    final data = response['data'] is Map
        ? Map<String, dynamic>.from(response['data'] as Map)
        : <String, dynamic>{};
    final rawVerify = data['mobile_verify'];
    int verifyFlag = 1;
    if (rawVerify is int) {
      verifyFlag = rawVerify;
    } else if (rawVerify is bool) {
      verifyFlag = rawVerify ? 1 : 0;
    } else if (rawVerify != null) {
      final s = rawVerify.toString().toLowerCase();
      verifyFlag = (s == '1' || s == 'true') ? 1 : 0;
    }
    return PhoneOtpVerifyResult(
      message: response['message']?.toString() ??
          'Phone number verified successfully',
      mobile: data['mobile']?.toString() ?? fallbackMobile,
      countryCode: data['country_code']?.toString() ?? fallbackCountryCode,
      mobileVerify: verifyFlag,
    );
  }
}

class SellerVerificationFieldRepository {
  Future<PhoneOtpSendResult> sendPhoneOtp({
    required String phoneNumber,
    required String countryCode,
  }) async {
    final response = await Api.post(
      url: Api.sendPhoneOtpApi,
      isJson: true,
      parameter: {
        'phone_number': phoneNumber,
        'country_code': countryCode,
      },
    );
    return PhoneOtpSendResult.fromResponse(response);
  }

  Future<PhoneOtpVerifyResult> verifyPhoneOtp({
    required String phoneNumber,
    required String countryCode,
    required String otp,
  }) async {
    final response = await Api.post(
      url: Api.verifyPhoneOtpApi,
      isJson: true,
      parameter: {
        'phone_number': phoneNumber,
        'country_code': countryCode,
        'otp': otp,
      },
    );
    return PhoneOtpVerifyResult.fromResponse(
      response,
      fallbackMobile: phoneNumber,
      fallbackCountryCode: countryCode,
    );
  }
  Future<List<VerificationFieldModel>> getSellerVerificationFields() async {
    try {
      Map<String, dynamic> parameters = {};

      Map<String, dynamic> response = await Api.get(
          url: Api.getVerificationFieldApi, queryParameters: parameters);

      List<VerificationFieldModel> modelList = (response['data'] as List)
          .map((e) => VerificationFieldModel.fromMap(e))
          .toList();

      return modelList;
    } catch (e) {
      throw "$e";
    }
  }

  Future<Map> setUserPhoneNumber({required String phoneNumber}) async {
    try {
      final user = HiveUtils.getUserDetails();
      final userId = user.id ?? HiveUtils.getUserId();

      Map response = await Api.post(
        url: Api.setUserPhoneNumberApi,
        parameter: {
          if (userId != null) 'user_id': userId,
          'phone_number': phoneNumber,
        },
      );

      return response;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map> sendVerificationField(
      {required Map<String, dynamic> data}) async {
    try {
      Map response =
          await Api.post(url: Api.sendVerificationRequestApi, parameter: data);

      return response;
    } catch (e) {
      rethrow;
    }
  }

  Future<VerificationRequestModel> getVerificationRequest() async {
    final user = HiveUtils.getUserDetails();
    final userId = user.id ?? int.tryParse(HiveUtils.getUserId()?.trim() ?? '');

    try {
      Map<String, dynamic> response = await Api.get(
        url: Api.getVerificationRequestApi,
      );

      final data = response['data'];
      if (data is! Map<String, dynamic>) {
        return VerificationRequestModel(
          userId: userId,
          verificationFieldValues: const <VerificationFieldValues>[],
        );
      }

      VerificationRequestModel model = VerificationRequestModel.fromJson(data);

      return model;
    } catch (e) {
      if (e.toString().toLowerCase().contains('no request found') ||
          e.toString().toLowerCase().contains('103')) {
        return VerificationRequestModel(
          userId: userId,
          verificationFieldValues: const <VerificationFieldValues>[],
        );
      }
      rethrow;
    }
  }
}

