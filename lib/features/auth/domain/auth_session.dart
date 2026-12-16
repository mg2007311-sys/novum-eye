import 'package:flutter/foundation.dart';

/// The person using the app, as the backend describes them.
@immutable
class AuthUser {
  const AuthUser({required this.id, required this.email, required this.displayName});

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final email = json['email'];
    if (id is! String || email is! String) {
      throw const FormatException('User payload is incomplete.');
    }
    return AuthUser(
      id: id,
      email: email,
      displayName: json['display_name'] as String? ?? email.split('@').first,
    );
  }

  final String id;
  final String email;
  final String displayName;

  @override
  String toString() => 'AuthUser($id)';
}
