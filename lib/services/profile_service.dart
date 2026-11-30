import '../config/google_oauth_config.dart';
import '../models/models.dart';
import 'huntr_backend.dart';

/// Loads and saves the signed-in user's profile on the backend.
class ProfileService {
  const ProfileService();

  Future<MyProfile> fetchMine(String token) async => fetchMyProfile(
      backendUrl: await GoogleOAuthConfig.loadBackendUrl(), token: token);

  Future<ProfileConfig> fetchConfig(String token) async => fetchProfileConfig(
      backendUrl: await GoogleOAuthConfig.loadBackendUrl(), token: token);

  Future<MyProfile> saveOnboarding(
          String token, OnboardingAnswers answers) async =>
      saveMyOnboarding(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        displayName: _blankToNull(answers.displayName),
        age: answers.age,
        latitude: answers.location.latitude,
        longitude: answers.location.longitude,
        lookingFor: _choiceNames(answers.lookingFor),
      );

  Future<MyProfile> updateProfile(String token, ProfileEdit edit) async =>
      updateMyProfile(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        displayName: _blankToNull(edit.displayName),
        bio: _blankToNull(edit.bio),
        age: edit.age,
        lookingFor: _choiceNames(edit.lookingFor),
        stats: edit.stats,
        socialLinks: edit.socialLinks,
      );

  /// The one sexual position my profile shows (null: do not show).
  Future<SexualPosition?> updatePosition(
          String token, SexualPosition? position) async =>
      SexualPosition.parse(await updateMyPosition(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        sexualPosition: position?.apiName,
      ));

  /// Whether I have a place; returns it as stored.
  Future<bool> updatePlace(String token, bool hasPlace) async => updateMyPlace(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        hasPlace: hasPlace,
      );

  /// My private note about someone (null: none).
  Future<String?> fetchNote(String token, int userId) async => fetchPersonNote(
      backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
      token: token,
      userId: userId);

  /// Saves my note about someone (empty: removed); what's kept.
  Future<String?> saveNote(String token, int userId, String body) async =>
      savePersonNote(
          backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
          token: token,
          userId: userId,
          body: body);

  /// Whom I starred (user ids), kept on the account.
  Future<List<int>> fetchFavorites(String token) async => fetchMyFavorites(
      backendUrl: await GoogleOAuthConfig.loadBackendUrl(), token: token);

  /// Stars someone, or unstars them.
  Future<void> setFavorite(String token, int userId,
          {required bool favorite}) async =>
      setMyFavorite(
          backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
          token: token,
          userId: userId,
          favorite: favorite);

  /// Saves whichever privacy settings are given.
  Future<PrivacySettings> updatePrivacy(String token,
          {bool? showOnline,
          bool? showDistance,
          bool? showOnMap,
          bool? showExactDistance,
          bool? notifyTaps,
          bool? notifyMessages,
          bool? notifyStoryReplies,
          String? notificationSound,
          bool? hideNsfw}) async =>
      updateMyPrivacy(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        showOnline: showOnline,
        showDistance: showDistance,
        showOnMap: showOnMap,
        showExactDistance: showExactDistance,
        notifyTaps: notifyTaps,
        notifyMessages: notifyMessages,
        notifyStoryReplies: notifyStoryReplies,
        notificationSound: notificationSound,
        hideNsfw: hideNsfw,
      );

  /// A new random anonymous name for me, from now on.
  Future<AnonymousName> changeAnonymousName(String token) async =>
      changeMyAnonymousName(
          backendUrl: await GoogleOAuthConfig.loadBackendUrl(), token: token);

  /// Permanently deletes the account and everything stored about it.
  Future<void> deleteAccount(String token) async => deleteMyAccount(
      backendUrl: await GoogleOAuthConfig.loadBackendUrl(), token: token);

  Future<void> updateLocation(String token, GeoPoint location) async =>
      updateMyLocation(
        backendUrl: await GoogleOAuthConfig.loadBackendUrl(),
        token: token,
        latitude: location.latitude,
        longitude: location.longitude,
        accuracy: location.accuracy,
      );

  static String? _blankToNull(String value) =>
      value.trim().isEmpty ? null : value.trim();

  static List<String> _choiceNames(Set<LookingFor> choices) =>
      [for (final choice in choices) choice.name];
}
