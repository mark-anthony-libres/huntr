import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'media_permission.dart';

import '../models/models.dart';
import '../screens/album_trade_screen.dart';
import '../screens/story_camera_screen.dart';
import '../services/huntr_backend.dart';
import '../services/location_service.dart' show LocationException;
import '../state/app_state.dart';
import '../state/messaging_state.dart';
import '../theme.dart';
import '../widgets/chat/media_confirm_screen.dart';
import '../widgets/photos/photo_file_check.dart';

/// Where chat photos and videos come from: the device's library and camera
/// (image_picker). Tests swap in their own.
class ChatMediaPicker {
  const ChatMediaPicker();

  static ChatMediaPicker instance = const ChatMediaPicker();

  Future<XFile?> pickImage() =>
      ImagePicker().pickImage(source: ImageSource.gallery);

  Future<XFile?> pickVideo() =>
      ImagePicker().pickVideo(source: ImageSource.gallery);

  /// A photo or a video from the library (which one is told by its bytes).
  Future<XFile?> pickMedia() => ImagePicker().pickMedia();

  /// A story from the album (verified people): a photo comes as a JPEG
  /// (an iPhone's HEIC too), no bigger than a story shows it, without its
  /// metadata; a video as it is (the backend compresses it).
  Future<XFile?> pickStoryMedia() => ImagePicker().pickMedia(
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 88,
      requestFullMetadata: false);

  bool get hasCamera => ImagePicker().supportsImageSource(ImageSource.camera);

  Future<XFile?> takePhoto() =>
      ImagePicker().pickImage(source: ImageSource.camera);

  Future<XFile?> recordVideo({Duration? maxDuration}) => ImagePicker()
      .pickVideo(source: ImageSource.camera, maxDuration: maxDuration);
}

/// The + menu next to the message box. With [onGif] (phones, where the
/// composer has no room for a separate GIF button) it offers GIFs too.
Future<void> showAttachMenu(BuildContext context,
    {required int conversationId,
    required Profile recipient,
    VoidCallback? onGif}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    // scrolls on short screens instead of overflowing
    isScrollControlled: true,
    builder: (context) => SafeArea(
        child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (key, icon, title, subtitle) in [
            if (onGif != null)
              (
                'gif',
                Icons.gif_box_outlined,
                'GIF or sticker',
                'Search GIPHY',
              ),
            (
              'album',
              Icons.photo_album_outlined,
              'Send album',
              'Share a private album, nothing in return'
            ),
            (
              'trade',
              Icons.swap_horiz_rounded,
              'Trade album',
              'Swap private albums with them'
            ),
            (
              'media',
              Icons.photo_library_outlined,
              'Send photo or video',
              'From your library'
            ),
            (
              'location',
              Icons.location_on_outlined,
              'Share location',
              'Where you are now, or live with them'
            ),
            (
              'camera',
              Icons.photo_camera_outlined,
              'Open camera',
              'Take a photo or record a video'
            ),
          ])
            ListTile(
              key: Key('attach-$key'),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: HuntrColors.orange.withValues(alpha: 0.14),
                ),
                child: Icon(icon, color: HuntrColors.orange),
              ),
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(subtitle,
                  style: const TextStyle(color: HuntrColors.muted)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              onTap: () => Navigator.of(context).pop(key),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Photos, videos and albums disappear a while after they’re first opened.',
              textAlign: TextAlign.center,
              style: TextStyle(color: HuntrColors.muted, fontSize: 13),
            ),
          ),
        ]),
      ),
    )),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'gif':
      onGif?.call();
    case 'album':
      await sendAlbum(context,
          conversationId: conversationId, recipient: recipient);
    case 'trade':
      await offerAlbumTrade(context,
          conversationId: conversationId, recipient: recipient);
    case 'media':
      await _send(context, conversationId, recipient,
          () => ChatMediaPicker.instance.pickMedia());
    case 'camera':
      await _camera(context, conversationId, recipient);
    case 'location':
      await showLocationMenu(context, conversationId, recipient);
  }
}

// ---- locations ----

/// Sends where I am now (once), or asks them to share live locations both
/// ways (nothing is shared until they accept). Positions are never stored.
/// [anonymous]: an anonymous chat, where only the one-time location goes
/// (and it's said what it can tell them).
Future<void> showLocationMenu(
    BuildContext context, int conversationId, Profile recipient,
    {bool anonymous = false}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
        child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('location-now'),
          leading: Icon(Icons.place_outlined, color: HuntrColors.orange),
          title: const Text('Send current location',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Where you are right now',
              style: TextStyle(color: HuntrColors.muted)),
          onTap: () => Navigator.of(context).pop('now'),
        ),
        if (anonymous)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              'They see exactly where you are, which can tell them who you '
              'are. It’s never saved.',
              style: TextStyle(color: HuntrColors.muted, fontSize: 13),
            ),
          ),
        if (!anonymous) ...[
          ListTile(
            key: const Key('location-live'),
            leading:
                Icon(Icons.share_location_rounded, color: HuntrColors.orange),
            title: const Text('Share live location',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text(
                'Ask to see each other on a map until one of you stops',
                style: TextStyle(color: HuntrColors.muted)),
            onTap: () => Navigator.of(context).pop('live'),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              'Only the two of you see it. It’s never saved, and either of '
              'you can stop live sharing any time.',
              style: TextStyle(color: HuntrColors.muted, fontSize: 13),
            ),
          ),
        ],
      ]),
    )),
  );
  if (choice == null || !context.mounted) return;
  final messaging = MessagingScope.read(context)!;
  final live = choice == 'live';
  if (!live) _say(context, 'Finding your location…');
  try {
    if (live) {
      await messaging.requestLiveLocation(conversationId, recipient);
    } else {
      await messaging.shareLocation(conversationId, recipient);
    }
    if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
  } on LocationException catch (error) {
    if (context.mounted) _say(context, error.message);
  } on BackendException catch (error) {
    if (context.mounted) _say(context, error.message);
  } catch (_) {
    if (context.mounted) {
      _say(
          context,
          live
              ? 'Live location couldn’t be requested. Please try again.'
              : 'Your location couldn’t be shared. Please try again.');
    }
  }
}

// ---- album trades ----

/// Offers one of my albums (full-screen choice, or with [sheet] a bottom
/// sheet; see [AlbumTradeScreen]). True once one was offered.
Future<bool> offerAlbumTrade(BuildContext context,
    {required int conversationId,
    required Profile recipient,
    bool sheet = false}) async {
  final messaging = MessagingScope.read(context)!;
  // one id per album chosen, so a retried offer is stored once
  final clientIds = <String, String>{};
  final pending = _pendingOffers(messaging, conversationId);
  return showAlbumTrade(
    context,
    AlbumTradeScreen(
      sheet: sheet,
      title: 'Trade an album',
      intro: 'Choose an album to offer ${_name(recipient)}. They can pick '
          'one of theirs in return.',
      sendingLabel: 'Offering',
      waiting: pending.keys.toSet(),
      onStopWaiting: (album) =>
          messaging.cancelTrade(conversationId, pending[album.id]!),
      onChosen: (album) => messaging.offerAlbum(
          conversationId, recipient, int.parse(album.id),
          clientId: clientIds.putIfAbsent(album.id, messaging.newClientId)),
    ),
  );
}

/// My trade offers in this chat still waiting for an answer, by album id:
/// those albums can't be offered or sent again while waiting (they can be
/// withdrawn: Stop sharing).
Map<String, AlbumTrade> _pendingOffers(
        MessagingState messaging, int conversationId) =>
    {
      for (final m in messaging.messagesOf(conversationId))
        if (m.trade case final trade?
            when trade.fromMe &&
                !trade.isShare &&
                trade.status == TradeStatus.pending &&
                trade.offeredAlbum != null)
          '${trade.offeredAlbum!.id}': trade,
    };

/// Sends one of my albums as it is, nothing in return (the same album can
/// be sent again any time, except while it's offered in a trade here and
/// waiting for an answer).
Future<void> sendAlbum(BuildContext context,
    {required int conversationId, required Profile recipient}) async {
  final messaging = MessagingScope.read(context)!;
  // one id per album chosen while this is open, so a retry is stored once
  final clientIds = <String, String>{};
  final pending = _pendingOffers(messaging, conversationId);
  await Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => AlbumTradeScreen(
      title: 'Send an album',
      waiting: pending.keys.toSet(),
      onStopWaiting: (album) =>
          messaging.cancelTrade(conversationId, pending[album.id]!),
      intro: 'Choose an album to send to ${_name(recipient)}. Nothing comes '
          'back in return.',
      note: 'They can open it for a while after they first look at it. '
          'Your album stays yours.',
      sendingLabel: 'Sending',
      onChosen: (album) => messaging.offerAlbum(
          conversationId, recipient, int.parse(album.id),
          clientId: clientIds.putIfAbsent(album.id, messaging.newClientId),
          share: true),
    ),
  ));
}

/// Answers a trade offered to me with one of my albums.
Future<void> answerAlbumTrade(BuildContext context,
    {required int conversationId,
    required Profile sender,
    required AlbumTrade trade}) async {
  final messaging = MessagingScope.read(context)!;
  final offered = trade.offeredAlbum?.name;
  await Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => AlbumTradeScreen(
      title: 'Trade back',
      intro: offered == null
          ? 'Choose one of your albums to trade back.'
          : '${_name(sender)} offered “$offered”. Choose one of your albums '
              'to trade back.',
      sendingLabel: 'Trading',
      onChosen: (album) =>
          messaging.respondToTrade(conversationId, trade, int.parse(album.id)),
    ),
  ));
}

String _name(Profile p) => p.name.isEmpty ? 'them' : p.name;

// ---- photos and videos ----

Future<void> _camera(
    BuildContext context, int conversationId, Profile recipient) async {
  final picker = ChatMediaPicker.instance;
  // (a computer's browser: the camera screen says so, and offers a file)
  if (!picker.hasCamera && !StoryCameraScreen.canChooseFile) {
    _say(context, 'There’s no camera available on this device.');
    return;
  }
  final mode = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('camera-photo'),
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Take a photo'),
          onTap: () => Navigator.of(context).pop('photo'),
        ),
        ListTile(
          key: const Key('camera-video'),
          leading: const Icon(Icons.videocam_outlined),
          title: const Text('Record a video'),
          onTap: () => Navigator.of(context).pop('video'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (mode == null || !context.mounted) return;
  final limits = AppScope.read(context).albumLimits;
  final maxDuration =
      limits == null ? null : Duration(seconds: limits.maxVideoSeconds);
  await _send(
    context,
    conversationId,
    recipient,
    // a computer's browser can't open the webcam from a file input: the
    // camera screen does (or offers a file when there's none)
    () => StoryCameraScreen.canChooseFile
        ? Navigator.of(context).push<XFile>(MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => StoryCameraScreen(
                story: false,
                photo: mode == 'photo',
                maxLength: maxDuration ?? const Duration(seconds: 60))))
        : mode == 'photo'
            ? picker.takePhoto()
            : picker.recordVideo(maxDuration: maxDuration),
    confirm: true,
  );
}

/// Picks (or captures), checks, optionally previews (Retake captures again),
/// then sends.
Future<void> _send(BuildContext context, int conversationId, Profile recipient,
    Future<XFile?> Function() pick,
    {bool confirm = false}) async {
  XFile? file;
  List<int> bytes;
  bool isVideo;
  while (true) {
    try {
      // camera / microphone / photos: asks, explains a denial, retries
      file = await withMediaPermission(context, pick);
    } on PlatformException {
      if (context.mounted) _say(context, 'That didn’t work. Please try again.');
      return;
    }
    if (file == null || !context.mounted) return;
    bytes = await file.readAsBytes();
    if (!context.mounted) return;
    isVideo = isVideoFile(bytes) || isWebmFile(bytes);
    final problem = _check(context, bytes, isVideo);
    if (problem != null) {
      _say(context, problem);
      return;
    }
    if (!confirm) break;
    final answer = await Navigator.of(context).push<String>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) =>
          MediaConfirmScreen(bytes: bytes, path: file!.path, isVideo: isVideo),
    ));
    if (!context.mounted || answer == null) return;
    if (answer == 'send') break;
  }
  final messaging = MessagingScope.read(context)!;
  await messaging.sendMedia(
      conversationId,
      recipient,
      LocalUpload(
          bytes: bytes,
          filename: file.name.isEmpty
              ? (isVideo ? 'video.mp4' : 'photo.jpg')
              : file.name,
          isVideo: isVideo));
}

/// Quick checks with the backend's limits (when known); it checks again.
String? _check(BuildContext context, List<int> bytes, bool isVideo) {
  if (bytes.isEmpty) return 'The file is empty.';
  final limits = AppScope.read(context).albumLimits;
  if (isVideo) {
    return limits == null
        ? null
        : checkPickedVideo(bytes, maxBytes: limits.maxVideoBytes);
  }
  return checkPickedPhoto(bytes, maxBytes: limits?.maxPhotoBytes ?? 1 << 40);
}

void _say(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
