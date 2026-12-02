import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/models.dart';
import '../services/huntr_backend.dart';
import '../state/app_state.dart';
import '../state/messaging_state.dart';
import '../widgets/chat/album_interest.dart';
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
  const TradedAlbumViewerScreen(
      {super.key, required this.message, this.ownerName});

  final ChatMessage message;

  /// Whose album it is (e.g. Sam), for the question at its end.
  final String? ownerName;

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
      final trade = widget.message.trade;
      final messaging = _messaging;
      return AlbumViewerPage(
          name: access.name,
          items: access.items,
          countdownPaused: access.view.countdownPaused,
          // not answered yet: whether I'm interested, after the last item
          ending: trade != null &&
                  messaging != null &&
                  trade.status == TradeStatus.completed &&
                  (trade.myInterest == null || trade.myInterest == 'pending')
              ? _Interest(
                  items: access.items,
                  name: widget.ownerName,
                  onAnswer: (yes) =>
                      messaging.answerAlbumInterest(widget.message, yes))
              : null);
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
      this.countdownPaused = false,
      this.ending});

  final String name;
  final List<StoredAlbumItem> items;

  /// One more page after the last item (e.g. whether I'm interested).
  final Widget? ending;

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
    final ending = widget.ending;
    final pages = items.length + (ending == null ? 0 : 1);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(items.isEmpty || _index >= items.length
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
                    itemCount: pages,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, i) => i >= items.length
                        ? KeyedSubtree(
                            key: const Key('albumEnding'), child: ending!)
                        : Center(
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
                                                icon:
                                                    Icons.broken_image_outlined,
                                                text:
                                                    'This photo could not be loaded.')),
                                  ),
                          ),
                  ),
                ),
                if (pages > 1) ...[
                  if (_index > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ArrowButton(
                          icon: Icons.chevron_left,
                          tooltip: 'Previous',
                          onPressed: () => _goTo(_index - 1)),
                    ),
                  if (_index < pages - 1)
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
                      child: PageDots(count: pages, current: _index),
                    ),
                  ),
                ],
              ]),
      ),
    );
  }
}

/// The album's last page, part of it: its last photo blurred behind, its
/// photos fanned out with how many there were, then whether I'm interested
/// (only me; they find out only on a yes), then what came of it.
class _Interest extends StatefulWidget {
  const _Interest({required this.items, required this.onAnswer, this.name});

  final List<StoredAlbumItem> items;
  final String? name;
  final Future<void> Function(bool yes) onAnswer;

  @override
  State<_Interest> createState() => _InterestState();
}

class _InterestState extends State<_Interest> {
  /// My answer, once saved (null: not yet).
  bool? _answered;

  /// A still of an item (a video's poster), if it has one.
  static String? _still(StoredAlbumItem item) =>
      item.thumbnailUrl ?? (item.isVideo ? null : item.url);

  /// "2 photos", "3 photos and a video".
  String get _seen {
    final videos = widget.items.where((i) => i.isVideo).length;
    final photos = widget.items.length - videos;
    String count(int n, String what) => n == 1 ? 'a $what' : '$n ${what}s';
    final parts = [
      if (photos > 0) count(photos, 'photo'),
      if (videos > 0) count(videos, 'video'),
    ];
    return 'That’s everything: ${parts.join(' and ')}';
  }

  @override
  Widget build(BuildContext context) {
    final stills = [
      for (final item in widget.items)
        if (_still(item) case final url?) url
    ];
    final answer = switch (_answered) {
      null => AlbumInterestPrompt(
          inside: true,
          name: widget.name,
          onAnswer: (yes) async {
            await widget.onAnswer(yes);
            if (mounted) setState(() => _answered = yes);
          }),
      true => AlbumInterestSent(inside: true, name: widget.name, onDone: () {}),
      false => Padding(
          key: const Key('albumInterestNobodyTold'),
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              widget.name == null || widget.name!.trim().isEmpty
                  ? 'Got it. Your answer stays private.'
                  : 'Got it. ${widget.name!.trim()} won’t know.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 16)),
        ),
    };
    return Stack(fit: StackFit.expand, children: [
      // the album carries on behind: its last photo, blurred and dimmed
      if (stills.isNotEmpty)
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
          child: Image.network(stills.last,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const SizedBox()),
        ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.55),
              Colors.black.withValues(alpha: 0.8),
            ],
          ),
        ),
      ),
      Center(
        child: SingleChildScrollView(
          // clear of the arrows at the sides
          padding: const EdgeInsets.fromLTRB(44, 24, 44, 48),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (stills.isNotEmpty) _Fan(urls: stills.take(3).toList()),
            const SizedBox(height: 16),
            Text(_seen,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 22),
            answer,
          ]),
        ),
      ),
    ]);
  }
}

/// Up to three of the album's photos, fanned out like a little stack.
class _Fan extends StatelessWidget {
  const _Fan({required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    const width = 78.0, height = 104.0;
    final turns = switch (urls.length) {
      1 => [0.0],
      2 => [-0.1, 0.1],
      _ => [-0.16, 0.0, 0.16],
    };
    return SizedBox(
      width: width + (urls.length - 1) * 46,
      height: height + 18,
      child: Stack(alignment: Alignment.center, children: [
        for (final (i, url) in urls.indexed)
          Transform.translate(
            offset: Offset((i - (urls.length - 1) / 2) * 46, i == 1 ? -6 : 0),
            child: Transform.rotate(
              angle: turns[i],
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(color: Colors.black54, blurRadius: 14)
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(url,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) =>
                          const ColoredBox(color: Colors.white12)),
                ),
              ),
            ),
          ),
      ]),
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
