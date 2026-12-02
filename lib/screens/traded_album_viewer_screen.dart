import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/models.dart';
import '../services/huntr_backend.dart';
import '../state/app_state.dart';
import '../state/messaging_state.dart';
import '../widgets/nsfw_warning.dart';
import '../widgets/photos/viewer_controls.dart';

/// The other person's album of a completed trade, opened. Like chat media:
/// a viewing session serves it only while it's open (heartbeats keep it),
/// my countdown is paused while I view (nothing closes or stops here), and
/// leaving ends the session - the countdown then starts - and drops what
/// it showed. Nothing is saved on the device.
///
/// With Don't show NSFW content (mine) on Yes, a sensitive-content warning
/// comes first: nothing is fetched and no session starts until View album;
/// Cancel (or Back) leaves with nothing started.
class TradedAlbumViewerScreen extends StatefulWidget {
  const TradedAlbumViewerScreen({super.key, required this.message});

  final ChatMessage message;

  @override
  State<TradedAlbumViewerScreen> createState() =>
      _TradedAlbumViewerScreenState();
}

class _TradedAlbumViewerScreenState extends State<TradedAlbumViewerScreen> {
  TradedAlbumAccess? _access;
  String? _error;
  bool _expired = false;
  Timer? _heartbeat;
  MessagingState? _messaging;

  /// Past the sensitive-content warning (at once with Show it).
  late bool _revealed = !(AppScope.maybeRead(context)?.hideNsfw ?? false);

  @override
  void initState() {
    super.initState();
    if (_revealed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  void _reveal() {
    setState(() => _revealed = true);
    _open();
  }

  Future<void> _open() async {
    final messaging = _messaging = MessagingScope.read(context)!;
    setState(() {
      _error = null;
      _expired = false;
    });
    try {
      final access = await messaging.viewTradedAlbum(widget.message);
      if (!mounted || access == null) return;
      setState(() => _access = access);
      _heartbeat = Timer.periodic(
          access.view.heartbeat, (_) => messaging.viewHeartbeat(access.view));
    } on MediaExpiredException catch (error) {
      if (mounted) {
        setState(() {
          _expired = true;
          _error = error.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is BackendException
            ? error.message
            : 'Check your connection and try again.');
      }
    }
  }

  /// Leaving: ends the session (my countdown starts) and drops the photos
  /// from memory.
  void _forget() {
    _heartbeat?.cancel();
    final access = _access;
    if (access != null) {
      unawaited(_messaging?.endView(access.view, widget.message));
    }
    for (final item in access?.items ?? const <StoredAlbumItem>[]) {
      unawaited(NetworkImage(item.imageUrl).evict());
    }
    _access = null;
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    // open: the album itself, as AlbumViewerPage shows any album sent
    if (_revealed && !_expired && _error == null && access != null) {
      return AlbumViewerPage(
          name: access.name,
          items: access.items,
          countdownPaused: access.view.countdownPaused);
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Album')),
      body: SafeArea(
        child: !_revealed
            ? SensitiveContentCover.album(
                coverUrl:
                    widget.message.trade?.theirAlbum?.previews.firstOrNull?.url,
                onView: _reveal,
                onCancel: () => Navigator.of(context).pop())
            : _expired
                ? _Note(
                    key: const Key('albumExpired'),
                    icon: Icons.timer_off_outlined,
                    text: _error ?? 'This album has expired.')
                : _error != null
                    ? _Note(
                        icon: Icons.error_outline_rounded,
                        text: _error!,
                        action: TextButton(
                            onPressed: _open, child: const Text('Try again')))
                    : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

/// An album as the person it was sent or traded to sees it: one photo or
/// video at a time on black, its name and "2 of 5" at the top, arrows and
/// dots. Their album of a trade (TradedAlbumViewerScreen, once open), and
/// my own album's "how they see it" (MyAlbumScreen's eye): the same page.
class AlbumViewerPage extends StatefulWidget {
  const AlbumViewerPage(
      {super.key,
      required this.name,
      required this.items,
      this.countdownPaused = false});

  final String name;
  final List<StoredAlbumItem> items;

  /// Says their timer starts when they close it (it's paused while open).
  final bool countdownPaused;

  @override
  State<AlbumViewerPage> createState() => _AlbumViewerPageState();
}

class _AlbumViewerPageState extends State<AlbumViewerPage> {
  int _index = 0;
  final PageController _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int index) => _pages.animateToPage(index,
      duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(items.isEmpty
            ? '“${widget.name}”'
            : '“${widget.name}” · ${_index + 1} of ${items.length}'),
        // under the title (beside it, a phone had no room for the name)
        bottom: widget.countdownPaused ? const _PausedNote() : null,
      ),
      body: SafeArea(
        child: items.isEmpty
            ? const _Note(
                icon: Icons.photo_library_outlined,
                text: 'This album is empty.')
            : Stack(children: [
                SwipeAnyDevice(
                  child: PageView.builder(
                    key: const Key('tradedAlbumPages'),
                    controller: _pages,
                    itemCount: items.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, i) => Center(
                      child: items[i].isVideo
                          ? _Video(
                              key: ValueKey(items[i].id),
                              item: items[i],
                              active: i == _index)
                          : InteractiveViewer(
                              child: Image.network(items[i].url,
                                  webHtmlElementStrategy:
                                      WebHtmlElementStrategy.fallback,
                                  errorBuilder: (context, error, stack) =>
                                      const _Note(
                                          icon: Icons.broken_image_outlined,
                                          text:
                                              'This photo could not be loaded.')),
                            ),
                    ),
                  ),
                ),
                if (items.length > 1) ...[
                  if (_index > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ArrowButton(
                          icon: Icons.chevron_left,
                          tooltip: 'Previous',
                          onPressed: () => _goTo(_index - 1)),
                    ),
                  if (_index < items.length - 1)
                    Align(
                      alignment: Alignment.centerRight,
                      child: ArrowButton(
                          icon: Icons.chevron_right,
                          tooltip: 'Next',
                          onPressed: () => _goTo(_index + 1)),
                    ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: PageDots(count: items.length, current: _index),
                    ),
                  ),
                ],
              ]),
      ),
    );
  }
}

/// One of their videos, streamed from its short-lived link.
class _Video extends StatefulWidget {
  const _Video({super.key, required this.item, required this.active});

  final StoredAlbumItem item;
  final bool active;

  @override
  State<_Video> createState() => _VideoState();
}

class _VideoState extends State<_Video> {
  late final VideoPlayerController _player =
      VideoPlayerController.networkUrl(Uri.parse(widget.item.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _player.addListener(_changed);
    _player.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      if (widget.active) _player.play();
    }, onError: (Object _) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(_Video oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _player.pause();
  }

  @override
  void dispose() {
    _player.removeListener(_changed);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const _Note(
          icon: Icons.videocam_off_outlined,
          text: 'This video could not be played.');
    }
    if (!_player.value.isInitialized) return const CircularProgressIndicator();
    final playing = _player.value.isPlaying;
    return GestureDetector(
      onTap: () => playing ? _player.pause() : _player.play(),
      child: AspectRatio(
        aspectRatio: _player.value.aspectRatio,
        child: Stack(fit: StackFit.expand, children: [
          VideoPlayer(_player),
          if (!playing)
            const Center(
                child: Icon(Icons.play_circle_fill_rounded,
                    size: 72, color: Colors.white70)),
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: VideoProgressIndicator(_player, allowScrubbing: true),
          ),
        ]),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: Colors.white54),
          const SizedBox(height: 14),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 16)),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ]),
      ),
    );
  }
}

/// My countdown is paused while I view: a line under the title.
class _PausedNote extends StatelessWidget implements PreferredSizeWidget {
  const _PausedNote();

  @override
  Size get preferredSize => const Size.fromHeight(28);

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
          key: Key('countdownPaused'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.timer_outlined, size: 16, color: Colors.white70),
            SizedBox(width: 6),
            Text('Timer starts when you close this',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
          ]),
    );
  }
}
