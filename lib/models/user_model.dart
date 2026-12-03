class UserProfileModel {
  final String name;
  final String email;
  final String initials;

  const UserProfileModel({
    required this.name,
    required this.email,
    required this.initials,
  });

  UserProfileModel copyWith({
    String? name,
    String? email,
    String? initials,
  }) {
    return UserProfileModel(
      name: name ?? this.name,
      email: email ?? this.email,
      initials: initials ?? this.initials,
    );
  }
}

class UserSettingsModel {
  final String currency;
  final bool notificationsEnabled;
  final bool biometricEnabled;
  final bool pinEnabled;
  final bool darkMode;

  const UserSettingsModel({
    required this.currency,
    required this.notificationsEnabled,
    required this.biometricEnabled,
    required this.pinEnabled,
    required this.darkMode,
  });

  UserSettingsModel copyWith({
    String? currency,
    bool? notificationsEnabled,
    bool? biometricEnabled,
    bool? pinEnabled,
    bool? darkMode,
  }) {
    return UserSettingsModel(
      currency: currency ?? this.currency,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      pinEnabled: pinEnabled ?? this.pinEnabled,
      darkMode: darkMode ?? this.darkMode,
    );
  }
}
