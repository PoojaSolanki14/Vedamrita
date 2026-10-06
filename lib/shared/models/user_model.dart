import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

/// How the current session was established.
enum AuthMode {
  /// No account. Everything is stored locally only.
  guest,

  /// Signed in with Google; bookmarks and history sync to Firestore.
  google,
}

/// The signed-in (or guest) user.
///
/// Deliberately not `firebase_auth.User` — the rest of the app should never
/// import Firebase types, so swapping providers later touches only the repo.
@immutable
class AppUser {
  const AppUser({
    required this.uid,
    required this.mode,
    this.displayName,
    this.email,
    this.photoUrl,
    this.createdAt,
  });

  /// A guest with no Firebase account at all. `uid` is the sentinel `guest`,
  /// which is never a valid Firebase uid, so local records can never collide
  /// with a real account's.
  const AppUser.guest()
      : uid = 'guest',
        mode = AuthMode.guest,
        displayName = null,
        email = null,
        photoUrl = null,
        createdAt = null;

  final String uid;
  final AuthMode mode;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final DateTime? createdAt;

  bool get isGuest => mode == AuthMode.guest;
  bool get isSignedIn => mode == AuthMode.google;

  /// Name shown in the profile header.
  String get name => displayName?.trim().isNotEmpty ?? false ? displayName!.trim() : 'Guest';

  /// Two-letter monogram for the avatar fallback. Falls back to ॐ for guests,
  /// which is nicer than an empty grey circle.
  String get initials {
    final String source = displayName?.trim() ?? '';
    if (source.isEmpty) return 'ॐ';

    final List<String> parts =
        source.split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'ॐ';

    String firstGrapheme(String s) => s.characters.first;

    if (parts.length == 1) return firstGrapheme(parts.first).toUpperCase();
    return (firstGrapheme(parts.first) + firstGrapheme(parts.last)).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        uid: json['uid'] as String,
        mode: json['mode'] == AuthMode.google.name ? AuthMode.google : AuthMode.guest,
        displayName: json['displayName'] as String?,
        email: json['email'] as String?,
        photoUrl: json['photoUrl'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uid': uid,
        'mode': mode.name,
        'displayName': displayName,
        'email': email,
        'photoUrl': photoUrl,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppUser &&
          other.uid == uid &&
          other.mode == mode &&
          other.displayName == displayName &&
          other.photoUrl == photoUrl;

  @override
  int get hashCode => Object.hash(uid, mode, displayName, photoUrl);
}
