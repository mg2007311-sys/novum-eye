import 'package:flutter/foundation.dart';

/// The pair of tokens that represent a signed-in session.
///
/// They are held in secure storage only. Nothing in this class is logged, and
/// [toString] is redacted so an accidental interpolation cannot leak them.
@immutable
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    final expiresIn = json['expires_in'];
    if (access is! String || refresh is! String || expiresIn is! num) {
      throw const FormatException('Token payload is incomplete.');
    }
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn.toInt())),
    );
  }

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  /// True when the access token is inside [skew] of expiring, so it is
  /// refreshed before a request can fail with a 401.
  bool isExpiredAt(DateTime now, {Duration skew = const Duration(seconds: 60)}) {
    return !now.isBefore(expiresAt.subtract(skew));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt.toIso8601String(),
      };

  AuthTokens copyWith({String? accessToken, String? refreshToken, DateTime? expiresAt}) => AuthTokens(
        accessToken: accessToken ?? this.accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
        expiresAt: expiresAt ?? this.expiresAt,
      );

  @override
  String toString() => 'AuthTokens(expiresAt: $expiresAt)';
}
