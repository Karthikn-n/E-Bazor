// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:Ebozor/utils/extensions/lib/adaptive_type.dart';

class UserModel {
  String? address;
  String? createdAt;
  int? customertotalpost;
  String? email;
  String? fcmId;
  String? firebaseId;
  int? id;
  int? isActive;
  bool? isProfileCompleted;
  String? type;
  String? mobile;
  String? countryCode;
  int? mobileVerify;
  String? name;
  String? lastName;
  int? isPersonalDetailShow;
  int? notification;
  String? profile;
  String? token;
  String? updatedAt;
  int? isVerified;

  UserModel(
      {this.address,
      this.createdAt,
      this.customertotalpost,
      this.email,
      this.fcmId,
      this.firebaseId,
      this.id,
      this.isActive,
      this.isProfileCompleted,
      this.type,
      this.mobile,
      this.countryCode,
      this.mobileVerify,
      this.name,
      this.lastName,
      this.notification,
      this.profile,
      this.token,
      this.updatedAt,
      this.isPersonalDetailShow,
      this.isVerified});

  UserModel.fromJson(Map<String, dynamic> json) {
    address = json['address'];
    createdAt = json['created_at'];
    customertotalpost = Adapter.forceInt(json['customertotalpost']);
    email = json['email'];
    fcmId = json['fcm_id'];
    firebaseId = json['firebase_id'];
    id = json['id'];
    isActive = Adapter.forceInt(json['isActive']);
    isProfileCompleted = json['isProfileCompleted'];
    type = json['type'];
    mobile = json['mobile'];
    countryCode = json['country_code']?.toString();
    final rawMobileVerify = json['mobile_verify'];
    if (rawMobileVerify is int) {
      mobileVerify = rawMobileVerify;
    } else if (rawMobileVerify is bool) {
      mobileVerify = rawMobileVerify ? 1 : 0;
    } else if (rawMobileVerify != null) {
      final s = rawMobileVerify.toString().toLowerCase();
      mobileVerify = (s == '1' || s == 'true') ? 1 : 0;
    } else {
      mobileVerify = null;
    }
    name = json['name'];
    lastName = json['last_name'];
    //notification = json['notification'];

    notification = (json['notification'] != null
        ? (json['notification'] is int)
            ? json['notification']
            : int.parse(json['notification'])
        : null);
    profile = json['profile'];
    token = json['token'];
    updatedAt = json['updated_at'];
    final rawVerified = json['is_verified'];
    if (rawVerified is int) {
      isVerified = rawVerified;
    } else if (rawVerified is bool) {
      isVerified = rawVerified ? 1 : 0;
    } else if (rawVerified != null) {
      final s = rawVerified.toString().toLowerCase();
      isVerified = (s == '1' || s == 'true') ? 1 : 0;
    } else {
      isVerified = null;
    }
    isPersonalDetailShow = (json['show_personal_details'] != null
        ? (json['show_personal_details'] is int)
            ? json['show_personal_details']
            : int.parse(json['show_personal_details'])
        : null);
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['address'] = address;
    data['created_at'] = createdAt;
    data['customertotalpost'] = customertotalpost;
    data['email'] = email;
    data['fcm_id'] = fcmId;
    data['firebase_id'] = firebaseId;
    data['id'] = id;
    data['isActive'] = isActive;
    data['isProfileCompleted'] = isProfileCompleted;
    data['type'] = type;
    data['mobile'] = mobile;
    data['country_code'] = countryCode;
    data['mobile_verify'] = mobileVerify;
    data['name'] = name;
    data['last_name'] = lastName;
    data['notification'] = notification;
    data['profile'] = profile;
    data['token'] = token;
    data['updated_at'] = updatedAt;
    data['show_personal_details'] = isPersonalDetailShow;
    data['is_verified'] = isVerified;
    return data;
  }

  String get displayName {
    final first = name?.trim() ?? '';
    final last = lastName?.trim() ?? '';
    if (first.isEmpty) return last;
    final nameParts = first.toLowerCase().split(RegExp(r'\s+'));
    if (last.isEmpty || nameParts.last == last.toLowerCase()) {
      return first;
    }
    return '$first $last';
  }

  @override
  String toString() {
    return 'UserModel(address: $address, createdAt: $createdAt, customertotalpost: $customertotalpost, email: $email, fcmId: $fcmId, firebaseId: $firebaseId, id: $id, isActive: $isActive, isProfileCompleted: $isProfileCompleted, type: $type, mobile: $mobile, name: $name, profile: $profile, token: $token, updatedAt: $updatedAt,notification:$notification,isPersonalDetailShow:$isPersonalDetailShow,isVerified:$isVerified)';
  }
}

class BuyerModel {
  int? id;
  String? name;
  String? profile;

  BuyerModel({this.id, this.name, this.profile});

  BuyerModel.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    name = json['name'];
    profile = json['profile'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = new Map<String, dynamic>();
    data['id'] = this.id;
    data['name'] = this.name;
    data['profile'] = this.profile;
    return data;
  }
}
