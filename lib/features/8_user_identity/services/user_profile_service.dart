import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class UserProfile {
  const UserProfile({this.name = '', this.greeting = '', this.priority = ''});

  final String name;
  final String greeting;
  final String priority;

  bool get hasValues =>
      name.trim().isNotEmpty ||
      greeting.trim().isNotEmpty ||
      priority.trim().isNotEmpty;
}

class UserProfileService {
  static const String _profileKey = 'active_user_profile_v1';

  Future<UserProfile> getProfile() async {
    final preferences = await SharedPreferences.getInstance();
    final encodedProfile = preferences.getString(_profileKey);
    if (encodedProfile == null) return const UserProfile();

    final decoded = jsonDecode(encodedProfile);
    if (decoded is! Map) {
      throw const FormatException('Data profil pengguna tidak valid.');
    }

    String readField(String key) {
      final value = decoded[key];
      if (value == null) return '';
      if (value is! String) {
        throw FormatException('Kolom profil "$key" tidak valid.');
      }
      return value;
    }

    return UserProfile(
      name: readField('name'),
      greeting: readField('greeting'),
      priority: readField('priority'),
    );
  }

  Future<void> saveProfile(UserProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _profileKey,
      jsonEncode({
        'name': profile.name.trim(),
        'greeting': profile.greeting.trim(),
        'priority': profile.priority.trim(),
      }),
    );
    if (!saved) {
      throw StateError('Profil pengguna gagal disimpan ke perangkat.');
    }
  }
}
