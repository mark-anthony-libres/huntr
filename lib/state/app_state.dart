import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/sample_data.dart';
import '../models/models.dart';
import '../services/device_preferences.dart';
import '../services/notification_sound.dart';
import '../services/splash_theme/splash_theme.dart';
import '../services/huntr_backend.dart' show AnonymousName;
import '../theme.dart';

/// All app state for the prototype. Swap the sample data and the simulated replies for a real
/// backend later; screens only talk to this class.
class AppState extends ChangeNotifier {
  AppState({
    List<Profile>? profiles,
    this.replyDelay = const Duration(milliseconds: 1400),
    this.acceptDelay = const Duration(seconds: 4),
    this.onSessionEnd,
    this.devicePreferences,
    bool sampleAlbums = true,
  }) : _profiles = profiles ?? buildSampleProfiles() {
    if (sampleAlbums) myAlbums.addAll(_sampleAlbums());
    _seedConversations();
    _seedRequests();
  }

  final Duration replyDelay;

  /// How long the simulated other person takes to answer a chat request.
  final Duration acceptDelay;
  final List<Profile> _profiles;
  final Set<String> _favorites = {};

  /// My private notes about people (by user id; null: none), as loaded.
  final Map<int, String?> _notes = {};
  final Set<String> _blocked = {};
  final Map<String, Conversation> _conversations = {};
  final _rnd = Random(3);
  int _msgSeq = 0;

  // ---- session ----
  /// Backend session token. Nothing past the sign-in screen is shown without it.
  String? sessionToken;

  bool get signedIn => sessionToken != null;

  /// A new user must accept the agreement before onboarding. Kept for this
  /// session only; acceptance isn't recorded on the backend yet.
  bool agreementAccepted = false;

  void startSession(String token) {
    sessionToken = token;
    notifyListeners();
  }

  void acceptAgreement() {
    agreementAccepted = true;
    notifyListeners();
  }

  /// Runs whenever the session ends (e.g. clears my photos on the device).
  final Future<void> Function()? onSessionEnd;

  /// Back to sign-in, e.g. when the backend rejects the token.
  void endSession() {
    unawaited(onSessionEnd?.call());
    sessionToken = null;
    profilePhotos = const [];
    maxProfilePhotos = null;
    if (albumLimits != null) myAlbums.clear(); // they came from the backend
    nearby = null;
    nearbyNextOffset = null;
    myRoam = null;
    _seenElsewhere.clear();
    _favorites.clear();
    _notes.clear();
    myUserId = null;
    myStats = const ProfileStats();
    mySocialLinks = const SocialLinks();
    anonymousMessaging = true;
    hideNsfw = true;
    _revealedNsfw.clear();
    notifications = (taps: true, messages: true, storyReplies: true);
    _notificationSound = NotificationSound.phoneDefault;
    _anonymousName = null;
    myIsNew = false;
    myVerified = false;
    myHasPlace = false;
    albumLimits = null;
    onboarded = false;
    agreementAccepted = false;
    notifyListeners();
  }

  // ---- me ----
  bool onboarded = false;

  /// Where I am: set at onboarding, then refreshed each time the app opens.
  GeoPoint? myLocation;

  void updateMyLocation(GeoPoint location) {
    myLocation = location;
    notifyListeners();
  }

  /// Where I roam (null: I don't): Explore (the list, the map, stories) is
  /// around it, and people there see me there, marked as roaming. My real
  /// location ([myLocation]) stays what chat and Nearby use.
  RoamSpot? myRoam;

  /// How far from where I am I can roam (km), as the backend says (null:
  /// not known yet).
  double? roamReachKm;

  /// How far a map goes from its middle (km, each way), as the backend says
  /// (Explore's map learns it): Roam's map keeps to it too.
  double? mapReachKm;

  void setMyRoam(RoamSpot? roam) {
    myRoam = roam;
    notifyListeners();
  }

  String myName = '';
  int myAge = 25;
  String myBio = '';
  Set<LookingFor> myLookingFor = {LookingFor.chat, LookingFor.friends};
  bool showDistance = true;
  bool showOnline = true;

  /// On Explore's map (blurred), while showing my distance too.
  bool showOnMap = true;

  /// Others see my exact distance (on by default, while showing my
  /// distance); off: approximate.
  bool showExactDistance = true;

  /// I may send anonymous messages (Settings); the backend enforces it.
  bool anonymousMessaging = true;

  /// My anonymous name in anonymous chats and Threads (null: not loaded).
  AnonymousName? _anonymousName;
  AnonymousName? get anonymousName => _anonymousName;
  set anonymousName(AnonymousName? name) {
    _anonymousName = name;
    notifyListeners();
  }

  /// Push notifications for each kind (Settings > Notifications), as saved
  /// on the backend.
  ({bool taps, bool messages, bool storyReplies}) notifications =
      (taps: true, messages: true, storyReplies: true);

  /// The sound notifications make (Settings > Notifications > Sound), as
  /// saved on the backend; an incoming message plays it in the app too.
  NotificationSound _notificationSound = NotificationSound.phoneDefault;
  NotificationSound get notificationSound => _notificationSound;
  set notificationSound(NotificationSound sound) {
    if (sound == _notificationSound) return;
    _notificationSound = sound;
    notifyListeners();
  }

  void updateNotifications({bool? taps, bool? messages, bool? storyReplies}) {
    notifications = (
      taps: taps ?? notifications.taps,
      messages: messages ?? notifications.messages,
      storyReplies: storyReplies ?? notifications.storyReplies,
    );
    notifyListeners();
  }

  void setAnonymousMessaging(bool enabled) {
    anonymousMessaging = enabled;
    notifyListeners();
  }

  /// "Don't show NSFW content" (Settings), as saved on the backend: yes
  /// (the default) covers NSFW-tagged photos and videos in Threads and asks
  /// before a private album is opened, sent or traded; no shows them as
  /// they are and asks nothing.
  bool hideNsfw = true;

  void setHideNsfw(bool hide) {
    if (hideNsfw == hide) return;
    hideNsfw = hide;
    notifyListeners();
  }

  /// There's a What's new entry I haven't seen (a dot on Settings and its
  /// What's new row), as the backend said when the app last asked.
  bool whatsNewUnseen = false;

  void setWhatsNewUnseen(bool unseen) {
    if (whatsNewUnseen == unseen) return;
    whatsNewUnseen = unseen;
    notifyListeners();
  }

  /// The NSFW posts whose photos and videos I chose to see (until I sign
  /// out or the app closes).
  final _revealedNsfw = <int>{};
  bool revealedNsfw(int postId) => _revealedNsfw.contains(postId);
  void revealNsfw(int postId) {
    if (_revealedNsfw.add(postId)) notifyListeners();
  }

  /// My stats: height, weight, body type, position, ..., Show Age, and
  /// the units I see heights and weights in.
  ProfileStats myStats = const ProfileStats();

  void setMyStats(ProfileStats stats) {
    myStats = stats;
    notifyListeners();
  }

  /// The sexual position my profile shows (null: do not show).
  SexualPosition? get mySexualPosition => myStats.sexualPosition;

  /// My Instagram, X, Facebook, TikTok (those I show).
  SocialLinks mySocialLinks = const SocialLinks();

  void setMySocialLinks(SocialLinks links) {
    mySocialLinks = links;
    notifyListeners();
  }

  /// My profile as other people see it (for "View profile").
  /// My user id and whether my account is new, from the backend (for my
  /// profile as others see it).
  int? myUserId;
  bool myIsNew = false;

  /// I have the blue check (my preview shows it).
  bool myVerified = false;

  /// The switch on Me: "Has a place" shows on my profile.
  bool myHasPlace = false;

  void setHasPlace(bool hasPlace) {
    if (myHasPlace == hasPlace) return;
    myHasPlace = hasPlace;
    notifyListeners();
  }

  /// Built by the same rules as other people's profiles, so the preview
  /// matches what they see: no alias means no name, the same avatar colour,
  /// and the "New" badge.
  Profile get myPublicProfile => Profile(
        id: 'me',
        // a real user: my photos show (as others see them)
        backendId: myUserId,
        name: myName.trim(),
        isNew: myIsNew,
        verified: myVerified,
        hasPlace: myHasPlace,
        age: myAge,
        distanceKm: 0,
        bio: myBio,
        interests: const [],
        lookingFor: myLookingFor,
        // as others see it: no age when I hide it
        ageHidden: !myStats.showAge,
        stats: myStats,
        socialLinks: mySocialLinks,
        // others only see the green dot when it's turned on
        online: showOnline,
        lastActive: DateTime.now(),
        hue: myUserId == null ? 28 : avatarHueFor(myUserId!),
        photoUrls: [for (final photo in profilePhotos) photo.url],
      );

  // ---- my profile photos (from the backend) ----
  /// My profile photos, default first. Loaded from the backend; never edited
  /// here directly.
  List<ProfilePhoto> profilePhotos = const [];

  /// The most profile photos allowed, as set by the backend (null until loaded).
  int? maxProfilePhotos;

  ProfilePhoto? get defaultPhoto {
    for (final photo in profilePhotos) {
      if (photo.isDefault) return photo;
    }
    return null;
  }

  void setProfilePhotos(List<ProfilePhoto> photos, {required int maxPhotos}) {
    profilePhotos = List.unmodifiable(photos);
    maxProfilePhotos = maxPhotos;
    notifyListeners();
  }

  // ---- my albums ----
  /// My private albums. One of them is sent when I send or accept a chat request.
  /// From the backend (see [setMyAlbums]); sample albums when there is none.
  final List<Album> myAlbums = [];

  /// What my albums may hold, as set by the backend (null until loaded, and
  /// for sample albums).
  AlbumLimits? albumLimits;

  /// My albums as loaded from the backend.
  void setMyAlbums(List<Album> albums, AlbumLimits limits) {
    myAlbums
      ..clear()
      ..addAll(albums);
    albumLimits = limits;
    notifyListeners();
  }

  /// One of my albums as the backend returned it after a change.
  void replaceMyAlbum(Album album) {
    final index = myAlbums.indexWhere((a) => a.id == album.id);
    if (index < 0) {
      myAlbums.add(album);
    } else {
      myAlbums[index] = album;
    }
    notifyListeners();
  }

  static List<Album> _sampleAlbums() => [
        Album(
            id: 'me-al0',
            name: 'Private',
            photos: const [
              AlbumPhoto(
                  id: 'me-al0-0', hue: 330, subject: PhotoSubject.selfie),
              AlbumPhoto(
                  id: 'me-al0-1', hue: 300, subject: PhotoSubject.nightOut),
              AlbumPhoto(id: 'me-al0-2', hue: 20, subject: PhotoSubject.gym),
            ].toList()),
        Album(
            id: 'me-al1',
            name: 'Weekend',
            photos: const [
              AlbumPhoto(id: 'me-al1-0', hue: 200, subject: PhotoSubject.beach),
              AlbumPhoto(id: 'me-al1-1', hue: 120, subject: PhotoSubject.hike),
            ].toList()),
      ];
  int _photoSeq = 0;
  int _albumSeq = 0;

  AlbumPhoto _newPhoto(PhotoSubject s) => AlbumPhoto(
      id: 'me-new${_photoSeq++}', hue: _rnd.nextDouble() * 360, subject: s);

  Album? myAlbumById(String? id) {
    for (final a in myAlbums) {
      if (a.id == id) return a;
    }
    return null;
  }

  Album createAlbum(String name) {
    final a = Album(
        id: 'me-album-${_albumSeq++}',
        name: name.trim().isEmpty ? 'New album' : name.trim());
    myAlbums.add(a);
    notifyListeners();
    return a;
  }

  void renameAlbum(String id, String name) {
    final a = myAlbumById(id);
    if (a == null || name.trim().isEmpty) return;
    a.name = name.trim();
    notifyListeners();
  }

  void deleteAlbum(String id) {
    myAlbums.removeWhere((a) => a.id == id);
    notifyListeners();
  }

  void addPhotoToAlbum(String albumId, PhotoSubject s) {
    myAlbumById(albumId)?.photos.add(_newPhoto(s));
    notifyListeners();
  }

  /// Without a backend: moves an album's photo from [from] to [to].
  void movePhotoInAlbum(String albumId, int from, int to) {
    final photos = myAlbumById(albumId)?.photos;
    if (photos == null) return;
    photos.insert(to, photos.removeAt(from));
    notifyListeners();
  }

  void removePhotoFromAlbum(String albumId, String photoId) {
    myAlbumById(albumId)?.photos.removeWhere((p) => p.id == photoId);
    notifyListeners();
  }

  /// One-line notices for the UI to show as snackbars (e.g. "Jordan accepted your request").
  final _events = StreamController<String>.broadcast();
  Stream<String> get events => _events.stream;

  @override
  void dispose() {
    _events.close();
    super.dispose();
  }

  void completeOnboarding(
      {required String name,
      required int age,
      required Set<LookingFor> lookingFor,
      String bio = '',
      GeoPoint? location}) {
    myName = name.trim();
    myAge = age;
    myLookingFor = lookingFor;
    myBio = bio.trim();
    myLocation = location;
    onboarded = true;
    notifyListeners();
  }

  void updateMe(
      {String? name,
      String? bio,
      int? age,
      Set<LookingFor>? lookingFor,
      bool? distance,
      bool? online,
      bool? onMap,
      bool? exactDistance}) {
    if (name != null) myName = name.trim();
    if (bio != null) myBio = bio.trim();
    if (age != null) myAge = age;
    if (lookingFor != null) myLookingFor = lookingFor;
    if (distance != null) showDistance = distance;
    if (online != null) showOnline = online;
    if (onMap != null) showOnMap = onMap;
    if (exactDistance != null) showExactDistance = exactDistance;
    notifyListeners();
  }

  // ---- explore ----
  ExploreFilters _filters = const ExploreFilters();
  ExploreFilters get filters => _filters;
  set filters(ExploreFilters f) {
    final remembered = jsonEncode(f.toJson());
    final changed = remembered != jsonEncode(_filters.toJson());
    _filters = f;
    notifyListeners();
    // remembered on this device (not the search text)
    if (changed) {
      unawaited(devicePreferences?.saveExploreFilters(remembered).catchError(
          (Object error) => debugPrint('Filters not saved: $error')));
    }
  }

  /// Choices kept on this device between launches (none in tests).
  final DevicePreferences? devicePreferences;

  /// The theme the app wears ([HuntrColors.palette]); the app's root
  /// listens to redraw everything when it changes. Remembered on this device.
  final appearance = ValueNotifier<HuntrPalette>(HuntrColors.palette);

  void usePalette(HuntrPalette palette) {
    if (appearance.value.id == palette.id) return;
    HuntrColors.use(palette);
    appearance.value = palette;
    rememberSplashTheme(palette);
    unawaited(devicePreferences?.saveThemeId(palette.id).catchError(
        (Object error) => debugPrint('Theme choice not saved: $error')));
  }

  /// How Explore lays people out (Settings → Appearance); remembered on
  /// this device. Null until chosen: then it's the default for the screen
  /// ([exploreLayoutFor]).
  ExploreLayout? _exploreLayout;

  /// The layout chosen in Settings → Appearance, or else the default: 3
  /// across on mobile (the app, and the website on a phone), 2 across on
  /// the website on a computer or tablet ([ExploreLayout.standardFor]).
  ExploreLayout exploreLayoutFor(double screenWidth) =>
      _exploreLayout ?? ExploreLayout.standardFor(screenWidth);

  set exploreLayout(ExploreLayout layout) {
    if (_exploreLayout == layout) return;
    _exploreLayout = layout;
    notifyListeners();
    unawaited(devicePreferences?.saveExploreLayout(layout.name).catchError(
        (Object error) => debugPrint('Explore layout not saved: $error')));
  }

  /// The chat's emoji bar: new users start with these four.
  static const defaultQuickReactions = ['❤️', '😆', '😮', '👍'];

  /// The most the bar holds (more are picked with +, without staying).
  static const maxQuickReactions = 8;

  /// The reactions on the chat's emoji bar, in their order (dragged around
  /// or into the bin there; one picked with + joins them); remembered on
  /// this device.
  List<String> _quickReactions = defaultQuickReactions;
  List<String> get quickReactions => _quickReactions;
  set quickReactions(List<String> reactions) {
    final kept = reactions.toSet().take(maxQuickReactions).toList();
    if (_sameList(kept, _quickReactions)) return;
    _quickReactions = List.unmodifiable(kept);
    notifyListeners();
    unawaited(devicePreferences?.saveQuickReactions(kept).catchError(
        (Object error) => debugPrint('Reactions not saved: $error')));
  }

  /// One picked with +: onto the end of the bar, while there's room.
  void addQuickReaction(String emoji) {
    if (_quickReactions.contains(emoji) ||
        _quickReactions.length >= maxQuickReactions) {
      return;
    }
    quickReactions = [..._quickReactions, emoji];
  }

  static bool _sameList(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

  /// How many played voice messages this device remembers (the oldest are
  /// forgotten first).
  static const _playedVoicesKept = 500;

  /// The voice messages I received and played on this device, oldest first:
  /// the others show as not played yet.
  final _playedVoices = <int>{};

  bool voicePlayed(int messageId) => _playedVoices.contains(messageId);

  void markVoicePlayed(int messageId) {
    if (!_playedVoices.add(messageId)) return;
    while (_playedVoices.length > _playedVoicesKept) {
      _playedVoices.remove(_playedVoices.first);
    }
    unawaited(devicePreferences
        ?.savePlayedVoices(_playedVoices.toList())
        .catchError((Object error) =>
            debugPrint('Played voice messages not saved: $error')));
  }

  /// What this device remembers, when the app starts.
  Future<void> loadDevicePreferences() async {
    try {
      final reactions = await devicePreferences?.readQuickReactions();
      if (reactions != null &&
          !_sameList(
              reactions.take(maxQuickReactions).toList(), _quickReactions)) {
        _quickReactions =
            List.unmodifiable(reactions.toSet().take(maxQuickReactions));
        notifyListeners();
      }
      _playedVoices.addAll(await devicePreferences?.readPlayedVoices() ?? []);
      final filters = await devicePreferences?.readExploreFilters();
      if (filters != null) {
        try {
          _filters = ExploreFilters.fromJson(
                  jsonDecode(filters) as Map<String, dynamic>)
              .copyWith(query: _filters.query);
          notifyListeners();
        } catch (_) {
          // unreadable: the defaults
        }
      }
      final layout =
          ExploreLayout.fromName(await devicePreferences?.readExploreLayout());
      if (layout != null && layout != _exploreLayout) {
        _exploreLayout = layout;
        notifyListeners();
      }
      final themeId = await devicePreferences?.readThemeId();
      final palette = huntrPalettes.where((p) => p.id == themeId).firstOrNull;
      if (palette != null && palette.id != appearance.value.id) {
        HuntrColors.use(palette);
        appearance.value = palette;
      }
      // the web page before the app starts wears it next time
      rememberSplashTheme(appearance.value);
    } catch (error) {
      debugPrint('Device preferences not loaded: $error');
    }
  }

  /// Real people nearby, nearest first (from the backend). While null,
  /// Explore shows the sample profiles.
  List<Profile>? nearby;

  /// Where the next page of [nearby] starts; null when there is no more.
  int? nearbyNextOffset;

  void setNearby(List<Profile> people,
      {required int? nextOffset, bool append = false}) {
    nearby = [if (append) ...?nearby, ...people];
    nearbyNextOffset = nextOffset;
    notifyListeners();
  }

  /// A person nearby as loaded on their own (e.g. with all their photos).
  void updateNearbyPerson(Profile person) {
    final people = nearby;
    if (people != null && people.any((p) => p.id == person.id)) {
      nearby = [for (final p in people) p.id == person.id ? person : p];
    } else if (_seenElsewhere.containsKey(person.id)) {
      _seenElsewhere[person.id] = person;
    } else {
      return;
    }
    notifyListeners();
  }

  /// People shown somewhere other than Explore's list (the map), by id:
  /// their profile opens from there too, without them joining the list.
  /// The most recent [_seenElsewhereLimit].
  final Map<String, Profile> _seenElsewhere = {};
  static const _seenElsewhereLimit = 1000;

  void rememberPeople(Iterable<Profile> people) {
    for (final p in people) {
      _seenElsewhere.remove(p.id); // to the end: the most recent
      _seenElsewhere[p.id] = p;
    }
    while (_seenElsewhere.length > _seenElsewhereLimit) {
      _seenElsewhere.remove(_seenElsewhere.keys.first);
    }
  }

  List<Profile> get _explored => nearby ?? _profiles;

  List<Profile> get visibleProfiles => _explored.where(showsInExplore).toList();

  /// Explore shows them (list or map): not blocked, and matching my filters.
  bool showsInExplore(Profile p) =>
      !_blocked.contains(p.id) &&
      (!_filters.favoritesOnly || _favorites.contains(p.id)) &&
      (!_filters.notesOnly || _hasNote(p.backendId)) &&
      _filters.matches(p);

  /// For With notes: from the backend, everyone it sent has one unless I
  /// removed it since; without it (the samples), only the notes I know of.
  bool _hasNote(int? id) =>
      id != null &&
      (_notes.containsKey(id) ? _notes[id] != null : nearby != null);

  List<Profile> get favoriteProfiles => _profiles
      .where((p) => _favorites.contains(p.id) && !_blocked.contains(p.id))
      .toList();

  int get onlineCount =>
      _explored.where((p) => p.online && !_blocked.contains(p.id)).length;

  Profile? profileById(String id) {
    for (final p in [...?nearby, ..._profiles]) {
      if (p.id == id) return p;
    }
    return _seenElsewhere[id];
  }

  bool isFavorite(String id) => _favorites.contains(id);

  /// Whether my note about them was loaded (or saved) yet.
  bool noteKnown(int userId) => _notes.containsKey(userId);

  /// My private note about them; null when there's none (or not loaded).
  String? noteAbout(int userId) => _notes[userId];

  void setNote(int userId, String? note) {
    final value = note == null || note.trim().isEmpty ? null : note;
    if (_notes.containsKey(userId) && _notes[userId] == value) return;
    _notes[userId] = value;
    notifyListeners();
  }

  void toggleFavorite(String id) => setFavorite(id, !isFavorite(id));

  void setFavorite(String id, bool favorite) {
    if (favorite == isFavorite(id)) return;
    favorite ? _favorites.add(id) : _favorites.remove(id);
    notifyListeners();
  }

  /// My favourites as saved on the account (by user id), in place of the
  /// ones here.
  void setFavorites(Iterable<int> userIds) {
    _favorites
      ..clear()
      ..addAll([for (final id in userIds) 'user-$id']);
    notifyListeners();
  }

  /// Back in the lists after an unblock (they show again once loaded).
  void unblock(String id) {
    if (_blocked.remove(id)) notifyListeners();
  }

  void block(String id) {
    _blocked.add(id);
    _favorites.remove(id);
    _conversations.remove(id);
    _connections.remove(id);
    _requests.remove(id);
    notifyListeners();
  }

  // ---- chat requests ----
  // Nobody can message anyone until a request is accepted. Accepting automatically shares the
  // accepter's album with the person who asked, and opens the chat for both.
  final Map<String, Connection> _connections = {};
  final Map<String, ChatRequest> _requests = {};

  Connection connectionWith(String id) => _connections[id] ?? Connection.none;
  bool canChat(String id) => connectionWith(id) == Connection.connected;
  ChatRequest? requestWith(String id) => _requests[id];

  List<ChatRequest> get incomingRequests => _requestsWhere(Connection.incoming);
  List<ChatRequest> get outgoingRequests => _requestsWhere(Connection.outgoing);

  List<ChatRequest> _requestsWhere(Connection c) {
    final list = _requests.values
        .where((r) =>
            _connections[r.profileId] == c && !_blocked.contains(r.profileId))
        .toList();
    list.sort((a, b) => b.sentAt.compareTo(a.sentAt));
    return list;
  }

  /// Sends a chat request with the album I want to share. Nothing is shared until they approve;
  /// then both chosen albums are sent to each other and the chat opens.
  void sendRequest(Profile p, {String? note, String? albumId}) {
    if (connectionWith(p.id) != Connection.none) return;
    final n = note?.trim();
    _connections[p.id] = Connection.outgoing;
    _requests[p.id] = ChatRequest(
        profileId: p.id,
        sentAt: DateTime.now(),
        note: n == null || n.isEmpty ? null : n,
        albumId: albumId);
    notifyListeners();
    // Simulated: the other person approves after a moment and picks one of their albums.
    Timer(acceptDelay, () {
      if (connectionWith(p.id) != Connection.outgoing) return;
      final theirs =
          p.albums.isEmpty ? null : p.albums[_rnd.nextInt(p.albums.length)];
      _connect(p,
          iAccepted: false, myAlbum: myAlbumById(albumId), theirAlbum: theirs);
      _events.add('${p.name} accepted your request. Albums shared.');
    });
  }

  void cancelRequest(String id) {
    if (connectionWith(id) != Connection.outgoing) return;
    _connections.remove(id);
    _requests.remove(id);
    notifyListeners();
  }

  /// Approves their request, sharing [albumId] from my albums. Their chosen album comes to me.
  void acceptRequest(Profile p, {String? albumId}) {
    if (connectionWith(p.id) != Connection.incoming) return;
    final req = _requests[p.id];
    _connect(p,
        iAccepted: true,
        myAlbum: myAlbumById(albumId),
        theirAlbum: p.albumById(req?.albumId));
  }

  void declineRequest(String id) {
    if (connectionWith(id) != Connection.incoming) return;
    _connections.remove(id);
    _requests.remove(id);
    notifyListeners();
  }

  void _connect(Profile p,
      {required bool iAccepted, Album? myAlbum, Album? theirAlbum}) {
    final req = _requests.remove(p.id);
    _connections[p.id] = Connection.connected;
    final c = conversationWith(p);
    final now = DateTime.now();
    if (req?.note != null) {
      // the request note becomes the first message, from whoever asked
      c.messages.add(Message(
          id: 'm${_msgSeq++}',
          fromMe: !iAccepted,
          text: req!.note!,
          sentAt: req.sentAt));
    }
    c.messages.add(Message(
      id: 'm${_msgSeq++}',
      fromMe: iAccepted,
      kind: MessageKind.notice,
      text: iAccepted
          ? 'You accepted ${p.name}\'s request'
          : '${p.name} accepted your request',
      sentAt: now,
    ));
    // both chosen albums are sent automatically: the requester's first, then the approver's
    final mine = myAlbum == null
        ? null
        : _albumMessage(fromMe: true, album: myAlbum, who: 'You', now: now);
    final theirs = theirAlbum == null
        ? null
        : _albumMessage(
            fromMe: false, album: theirAlbum, who: p.name, now: now);
    for (final m in iAccepted ? [theirs, mine] : [mine, theirs]) {
      if (m != null) c.messages.add(m);
    }
    if (!iAccepted && _openChat != p.id) c.unread++;
    notifyListeners();
  }

  Message _albumMessage(
          {required bool fromMe,
          required Album album,
          required String who,
          required DateTime now}) =>
      Message(
        id: 'm${_msgSeq++}',
        fromMe: fromMe,
        kind: MessageKind.album,
        text: '$who shared "${album.name}"',
        album: List.of(album.photos),
        albumName: album.name,
        sentAt: now,
      );

  Future<void> refresh() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _profiles.shuffle(_rnd);
    _profiles.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    notifyListeners();
  }

  // ---- chat ----
  List<Conversation> get conversations {
    final list =
        _conversations.values.where((c) => c.messages.isNotEmpty).toList();
    list.sort((a, b) => b.last!.sentAt.compareTo(a.last!.sentAt));
    return list;
  }

  int get totalUnread =>
      _conversations.values.fold(0, (sum, c) => sum + c.unread);

  /// Unread messages plus requests waiting for my answer, for the Chats tab badge.
  int get chatsBadge => totalUnread + incomingRequests.length;

  Conversation conversationWith(Profile p) =>
      _conversations.putIfAbsent(p.id, () => Conversation(profile: p));

  void markRead(Profile p) {
    final c = _conversations[p.id];
    if (c == null || c.unread == 0) return;
    c.unread = 0;
    notifyListeners();
  }

  void deleteConversation(String id) {
    _conversations.remove(id);
    notifyListeners();
  }

  /// Sends a message and simulates the other person reading and answering.
  void send(Profile p, String text, {bool activeChat = true}) {
    final t = text.trim();
    if (t.isEmpty || !canChat(p.id)) return;
    final c = conversationWith(p);
    final msg = Message(
        id: 'm${_msgSeq++}',
        fromMe: true,
        text: t,
        sentAt: DateTime.now(),
        status: MessageStatus.sent);
    c.messages.add(msg);
    notifyListeners();

    Timer(replyDelay ~/ 2, () {
      msg.status = MessageStatus.read;
      c.typing = true;
      notifyListeners();
    });
    Timer(replyDelay, () {
      if (!_conversations.containsKey(p.id)) return;
      c.typing = false;
      c.messages.add(Message(
        id: 'm${_msgSeq++}',
        fromMe: false,
        text: sampleReplies[_rnd.nextInt(sampleReplies.length)],
        sentAt: DateTime.now(),
      ));
      if (!activeChat || _openChat != p.id) c.unread++;
      notifyListeners();
    });
  }

  String? _openChat;
  void setOpenChat(String? id) => _openChat = id;

  void _seedConversations() {
    final now = DateTime.now();
    final seeds = _profiles.take(5).toList();
    const openers = [
      ['Hey there! Saw you like hiking too', 'We should do a trail sometime'],
      ['Hi! Love your bio 😄'],
      ['Morning! ☕'],
      ['Are you going to the event Saturday?'],
      ['Haha that photo is great'],
    ];
    for (var i = 0; i < seeds.length; i++) {
      _connections[seeds[i].id] = Connection.connected;
      final c = conversationWith(seeds[i]);
      final a = seeds[i].albums.first;
      c.messages.add(Message(
        id: 'm${_msgSeq++}',
        fromMe: false,
        kind: MessageKind.album,
        text: '${seeds[i].name} shared "${a.name}"',
        album: List.of(a.photos),
        albumName: a.name,
        sentAt: now.subtract(Duration(minutes: 9 + i * 41)),
      ));
      final lines = openers[i];
      for (var j = 0; j < lines.length; j++) {
        c.messages.add(Message(
          id: 'm${_msgSeq++}',
          fromMe: false,
          text: lines[j],
          sentAt: now.subtract(Duration(minutes: 7 + i * 41 - j)),
        ));
      }
      c.unread = i < 2 ? lines.length : 0;
    }
  }

  void _seedRequests() {
    final now = DateTime.now();
    const notes = [
      'Hey! Saw we\'re both into coffee ☕',
      null,
      'Hi! You seem cool, chat?'
    ];
    final from = _profiles.skip(5).take(3).toList();
    for (var i = 0; i < from.length; i++) {
      _connections[from[i].id] = Connection.incoming;
      _requests[from[i].id] = ChatRequest(
          profileId: from[i].id,
          sentAt: now.subtract(Duration(minutes: 3 + i * 25)),
          note: notes[i],
          albumId: from[i].albums.first.id);
    }
  }
}

/// Makes [AppState] available to the widget tree and rebuilds dependents when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// [of], or null where there's no app state (some tests).
  static AppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;

  /// [read], or null where there's no app state (some tests).
  static AppState? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()?.notifier;
}
