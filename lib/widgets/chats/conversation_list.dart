import 'dart:async';

import 'package:flutter/material.dart';

import '../../screens/chat_screen.dart';
import '../../screens/chats_screen.dart' show timeLabel;
import '../../services/huntr_backend.dart';
import '../../state/app_state.dart';
import '../../state/messaging_state.dart';
import '../../theme.dart';
import 'chat_row_frame.dart';
import '../chat/guest_chat_bits.dart' show GuestTag;
import '../load_more_row.dart';
import '../pill_tabs.dart';
import '../anonymous_avatar.dart';
import '../avatar.dart';
import '../me/section_states.dart';
import '../profile_tile.dart' show NewBadge;
import 'empty_chats.dart';

/// My conversations from the backend, newest activity first, with the last
/// message and unread count, in two tabs: Direct, and Anonymous (anonymous
/// conversations, both ways). Live events and syncs update it.
class ConversationList extends StatefulWidget {
  const ConversationList(
      {super.key, required this.messaging, required this.onExplore});

  final MessagingState messaging;
  final VoidCallback onExplore;

  @override
  State<ConversationList> createState() => _ConversationListState();
}

/// Chats' filters: All, Online (connected or active in the last 30
/// minutes), Favorites, Unread. The Anonymous tab has All and Unread.
/// [guests]: only my guest chats (the Anonymous tab only).
enum _ChatFilter { all, online, favorites, unread, guests }

class _ConversationListState extends State<ConversationList> {
  String _query = '';
  _ChatFilter _filter = _ChatFilter.all;
  bool get _unreadOnly => _filter == _ChatFilter.unread;

  /// A filter chosen: the list loads again (who's online, unread counts),
  /// then shows only those.
  void _choose(_ChatFilter filter) {
    if (filter != _filter) unawaited(widget.messaging.refresh());
    setState(() => _filter = filter);
  }

  /// The Anonymous tab is shown (otherwise Direct).
  bool _anonymous = false;

  /// Wide screens: the conversation open on the right.
  int? _selected;

  /// The list beside an open chat, from this width on.
  static const _twoPaneWidth = 900.0;
  static const _listWidth = 380.0;

  @override
  Widget build(BuildContext context) {
    final messaging = widget.messaging;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    final all =
        _anonymous ? messaging.anonymousConversations : messaging.conversations;
    final loadError =
        _anonymous ? messaging.anonymousLoadError : messaging.loadError;
    final unreadTotal =
        _anonymous ? messaging.anonymousUnread : messaging.directUnread;
    final more = messaging.hasMore(anonymous: _anonymous);
    final loadMore = LoadMoreRow(
      // a new one per page, so each end asks again
      key: ValueKey('more-$_anonymous-${all?.length}'),
      onVisible: () => messaging.loadMore(anonymous: _anonymous),
    );
    final app = AppScope.of(context);
    // guest chats (from my guest link): anonymous chats, with their filter
    final anyGuests =
        _anonymous && (all ?? const []).any((c) => c.guest != null);
    final matching = (all ?? const []).where((c) {
      switch (_filter) {
        case _ChatFilter.all:
          break;
        case _ChatFilter.online:
          if (!c.other.activeAt(now)) return false;
        case _ChatFilter.favorites:
          if (!app.isFavorite(c.other.id)) return false;
        case _ChatFilter.unread:
          if (c.unreadCount == 0) return false;
        case _ChatFilter.guests:
          if (c.guest == null) return false;
      }
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return c.other.name.toLowerCase().contains(q) ||
          (c.lastMessage?.body.toLowerCase().contains(q) ?? false);
    });
    // pinned ones first, wherever they are in what's loaded
    final list = [
      ...matching.where((c) => c.pinned),
      ...matching.where((c) => !c.pinned),
    ];

    // Wide screens: the list on the left, the open chat on the right.
    final width = MediaQuery.sizeOf(context).width;
    final twoPane = width >= _twoPaneWidth;
    final side = twoPane
        ? 12.0
        : width > 752
            ? (width - 720) / 2
            : 16.0;
    EdgeInsets pad(double top, double bottom) =>
        EdgeInsets.fromLTRB(side, top, side, bottom);
    final selected =
        twoPane && _selected != null ? messaging.summary(_selected!) : null;

    void open(ConversationSummary c) {
      if (twoPane) {
        setState(() => _selected = c.id);
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) =>
              ChatScreen.conversation(conversationId: c.id, other: c.other)));
    }

    final listPane = Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: HuntrColors.orange,
          onRefresh: messaging.sync,
          child: CustomScrollView(slivers: [
            SliverPadding(
              padding: pad(12, 12),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: ShaderMask(
                    shaderCallback: HuntrColors.accentGradient.createShader,
                    child: Text('Chats',
                        style: text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ),
            ),
            // ---- Direct / Anonymous ----
            SliverPadding(
              padding: pad(0, 12),
              sliver: SliverToBoxAdapter(
                child: _Tabs(
                  anonymous: _anonymous,
                  directUnread: messaging.directUnread,
                  anonymousUnread: messaging.anonymousUnread,
                  onChanged: (anonymous) => setState(() {
                    _anonymous = anonymous;
                    _filter = _ChatFilter.all;
                  }),
                ),
              ),
            ),
            SliverPadding(
              padding: pad(0, 12),
              sliver: SliverToBoxAdapter(
                // one line: compact chips, sliding sideways when the column
                // is too narrow for them all (the wide layout's list), the
                // ones past its edge fading out
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.white, Colors.transparent],
                    stops: [0.9, 1],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(spacing: 6, children: [
                      for (final filter in _ChatFilter.values)
                        // someone anonymous can't be a favourite; guest
                        // chats are only anonymous (and only once I have one)
                        if (_anonymous
                            ? filter == _ChatFilter.all ||
                                filter == _ChatFilter.unread ||
                                (filter == _ChatFilter.guests &&
                                    (anyGuests || _filter == filter))
                            : filter != _ChatFilter.guests)
                          ChoiceChip(
                            key: Key(filter == _ChatFilter.unread
                                ? 'unreadChats'
                                : 'chatFilter-${filter.name}'),
                            label: Text(switch (filter) {
                              _ChatFilter.all => 'All',
                              _ChatFilter.online => 'Active',
                              _ChatFilter.favorites => 'Favorites',
                              _ChatFilter.guests => 'Guests',
                              _ChatFilter.unread =>
                                'Unread${unreadTotal > 0 ? ' ($unreadTotal)' : ''}',
                            }),
                            selected: _filter == filter,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            labelStyle: const TextStyle(fontSize: 13.5),
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            onSelected: (_) => _choose(filter),
                          ),
                      // room to scroll the last one clear of the fade
                      const SizedBox(width: 16),
                    ]),
                  ),
                ),
              ),
            ),
            if (all == null && loadError != null)
              SliverPadding(
                padding: pad(4, 16),
                sliver: SliverToBoxAdapter(
                  child: LoadFailedCard(
                    title: "Couldn't load your chats",
                    message: loadError,
                    onRetry: messaging.refresh,
                    retryKey: const Key('chatsRetry'),
                  ),
                ),
              )
            else if (all == null)
              SliverPadding(
                padding: pad(4, 16),
                sliver: const SliverToBoxAdapter(
                    child: LoadingRows(count: 4, height: 72)),
              )
            else if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _anonymous
                    ? const _NoAnonymousChats()
                    : EmptyChats(onExplore: widget.onExplore),
              )
            else ...[
              SliverPadding(
                padding: pad(0, 8),
                sliver: SliverToBoxAdapter(
                  child: TextField(
                    key: const Key('chatSearch'),
                    decoration: const InputDecoration(
                        hintText: 'Search chats',
                        prefixIcon: Icon(Icons.search)),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              ),
              // nothing matches among those loaded: look further
              if (list.isEmpty && more)
                SliverToBoxAdapter(child: loadMore)
              else if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          _unreadOnly && _query.isEmpty
                              ? Icons.mark_chat_read_outlined
                              : Icons.search_off_rounded,
                          size: 40,
                          color: HuntrColors.muted),
                      const SizedBox(height: 10),
                      Text(
                          key: const Key('chatsNoMatch'),
                          _query.isNotEmpty
                              ? 'No chats match'
                              : switch (_filter) {
                                  _ChatFilter.unread => "You're all caught up",
                                  _ChatFilter.online =>
                                    'Nobody you chat with is active',
                                  _ChatFilter.favorites =>
                                    'No chats with your favorites',
                                  _ChatFilter.guests => 'No guest chats',
                                  _ChatFilter.all => 'No chats match',
                                },
                          style: const TextStyle(color: HuntrColors.muted)),
                    ]),
                  ),
                )
              else
                SliverPadding(
                  // rows reach a little past the column so their text lines
                  // up with the search box
                  padding: EdgeInsets.symmetric(horizontal: side - 8),
                  sliver: SliverList.builder(
                    // and, while there's more, a last row that loads the
                    // next page when it's reached (built only then)
                    itemCount: list.length + (more ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == list.length) return loadMore;
                      final c = list[i];
                      return _ConversationRow(
                        conversation: c,
                        now: now,
                        typing: messaging.isTyping(c.id),
                        selected: c.id == selected?.id,
                        onTap: () => open(c),
                        onLongPress: () => _peek(context, messaging, c, open),
                      );
                    },
                  ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ]),
        ),
      ),
    );
    if (!twoPane) return listPane;
    return Row(children: [
      SizedBox(width: _listWidth, child: listPane),
      const VerticalDivider(width: 1, color: HuntrColors.border),
      Expanded(
        child: selected == null
            ? const _NoChatOpen()
            // a new chat screen per conversation (its own state and session)
            : ChatScreen.conversation(
                key: ValueKey('chat-${selected.id}'),
                conversationId: selected.id,
                other: selected.other,
                onClose: () => setState(() => _selected = null)),
      ),
    ]);
  }
}

/// A conversation held in the list: its latest messages over the list,
/// without opening it - they aren't marked read, so the other person doesn't
/// see that they were (as on Instagram). Open chat opens it as a tap would.
Future<void> _peek(BuildContext context, MessagingState messaging,
    ConversationSummary c, void Function(ConversationSummary) open) async {
  final messages = messaging.peek(c.id);
  final opened = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.7),
    builder: (context) => _Peek(
        conversation: c,
        messages: messages,
        onPin: c.anonymous != null
            ? null
            : () => togglePinned(context, messaging, c.id, !c.pinned)),
  );
  if (opened == true && context.mounted) open(c);
}

class _Peek extends StatelessWidget {
  const _Peek({required this.conversation, required this.messages, this.onPin});

  final ConversationSummary conversation;
  final Future<List<ChatMessage>?> messages;

  /// Pin or unpin it (direct chats).
  final VoidCallback? onPin;

  /// How many of the latest are shown.
  static const _shown = 8;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final height = MediaQuery.sizeOf(context).height;
    return Dialog(
      key: Key('chatPeek-${c.id}'),
      backgroundColor: HuntrColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 420, maxHeight: height * 0.62),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // who, that it's only a look (not read), and a way out
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
            child: Row(children: [
              Avatar(profile: c.other, size: 40, showOnline: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.other.nameAndAge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    const Text('Not marked as read',
                        key: Key('chatPeekNotRead'),
                        style: TextStyle(
                            color: HuntrColors.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              IconButton(
                key: const Key('chatPeekClose'),
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close_rounded, color: HuntrColors.muted),
              ),
            ]),
          ),
          const Divider(height: 1, color: HuntrColors.border),
          Flexible(
            child: FutureBuilder<List<ChatMessage>?>(
              future: messages,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final all = snapshot.data;
                if (all == null || all.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        all == null
                            ? "The messages couldn't be loaded."
                            : 'No messages yet.',
                        style: const TextStyle(color: HuntrColors.muted)),
                  );
                }
                final shown = all.length > _shown
                    ? all.sublist(all.length - _shown)
                    : all;
                return ListView(
                  key: const Key('chatPeekMessages'),
                  shrinkWrap: true,
                  // the latest at the bottom, in view
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  children: [
                    for (var i = shown.length - 1; i >= 0; i--)
                      _PeekBubble(
                          message: shown[i],
                          // a little more room where the other one starts
                          newSender:
                              i > 0 && shown[i - 1].fromMe != shown[i].fromMe),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1, color: HuntrColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(children: [
              if (onPin case final pin?) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('chatPeekPin'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: HuntrColors.border),
                      minimumSize: const Size.fromHeight(46),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      pin();
                    },
                    icon: Icon(
                        conversation.pinned
                            ? Icons.push_pin_outlined
                            : Icons.push_pin_rounded,
                        size: 18),
                    label: Text(conversation.pinned ? 'Unpin' : 'Pin'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  key: const Key('chatPeekOpen'),
                  style: FilledButton.styleFrom(
                    backgroundColor: HuntrColors.orange,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Open chat',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One message in the preview: mine on the right, theirs on the left, as
/// the chat list says it (a photo, a sticker, ...).
class _PeekBubble extends StatelessWidget {
  const _PeekBubble({required this.message, this.newSender = false});

  final ChatMessage message;

  /// The one before it was from the other person: a little more room.
  final bool newSender;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(top: newSender ? 10 : 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        constraints: const BoxConstraints(maxWidth: 250),
        decoration: BoxDecoration(
          color: mine ? HuntrColors.orange : HuntrColors.surfaceHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(message.preview,
            style: TextStyle(
                color: mine ? Colors.white : null, fontSize: 14, height: 1.3)),
      ),
    );
  }
}

/// Direct and Anonymous, each with its unread count.
class _Tabs extends StatelessWidget {
  const _Tabs(
      {required this.anonymous,
      required this.directUnread,
      required this.anonymousUnread,
      required this.onChanged});

  final bool anonymous;
  final int directUnread;
  final int anonymousUnread;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => PillTabs(
        selected: anonymous ? 1 : 0,
        onChanged: (i) => onChanged(i == 1),
        tabs: [
          PillTab(
              key: const Key('directTab'),
              icon: Icons.forum_outlined,
              label: 'Direct',
              badge: directUnread),
          PillTab(
              key: const Key('anonymousTab'),
              icon: Icons.theater_comedy_outlined,
              label: 'Anonymous',
              badge: anonymousUnread),
        ],
      );
}

/// The Anonymous tab, empty.
class _NoAnonymousChats extends StatelessWidget {
  const _NoAnonymousChats();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      key: Key('noAnonymousChats'),
      padding: EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
            width: 80,
            height: 80,
            child: AnonymousArt(animal: 'fox', radius: 40, size: 80)),
        SizedBox(height: 18),
        Text('No anonymous chats yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text(
            'Anonymous messages you send or receive show up here. '
            'Nobody sees who sent them.',
            textAlign: TextAlign.center,
            style: TextStyle(color: HuntrColors.muted)),
      ]),
    );
  }
}

/// Wide screens, before a chat is chosen.
class _NoChatOpen extends StatelessWidget {
  const _NoChatOpen();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: HuntrColors.night,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.forum_outlined, size: 56, color: HuntrColors.muted),
          SizedBox(height: 14),
          Text('Choose a chat',
              key: Key('noChatOpen'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('Your conversations open here.',
              style: TextStyle(color: HuntrColors.muted)),
        ]),
      ),
    );
  }
}

/// In a conversation where I'm the anonymous one: whom they see.
class _MaskBadge extends StatelessWidget {
  const _MaskBadge({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        key: const Key('maskBadge'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: HuntrColors.orange.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.theater_comedy_outlined,
              size: 13, color: HuntrColors.orange),
          const SizedBox(width: 4),
          Flexible(
            child: Text('as $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: HuntrColors.orange)),
          ),
        ]),
      ),
    );
  }
}

/// One conversation: photo, name, last message, time and unread count.
/// Unread ones stand out with a warm tint and a bold preview.
class _ConversationRow extends StatelessWidget {
  const _ConversationRow(
      {required this.conversation,
      required this.now,
      required this.onTap,
      this.onLongPress,
      this.selected = false,
      this.typing = false});

  final ConversationSummary conversation;
  final DateTime now;
  final VoidCallback onTap;

  /// Held: its latest messages, without opening it ([_peek]).
  final VoidCallback? onLongPress;

  /// They're typing in this chat right now: shown instead of the preview.
  final bool typing;

  /// Open on the right (wide screens).
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final last = c.lastMessage;
    final unread = c.unreadCount > 0;
    final text = Theme.of(context).textTheme;
    return ChatRowFrame(
      unread: unread,
      selected: selected,
      inkKey: Key('conversation-${c.id}'),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(children: [
        // where I'm the anonymous one: a mask over their picture
        c.anonymous?.onlyMeMasked == true
            ? MaskOverlay(
                size: 56,
                activeUntil: c.other.activeUntil,
                child: Avatar(profile: c.other, size: 56, showOnline: false))
            // the blue dot: active in the last 20 minutes
            : Avatar(
                profile: c.other,
                size: 56,
                showOnline: false,
                showActive: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Row(children: [
                    Flexible(
                      child: Text(c.other.nameAndAge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              color: Colors.white,
                              fontWeight:
                                  unread ? FontWeight.w800 : FontWeight.w700)),
                    ),
                    // roughly how far, when they show it
                    if (c.other.approximateDistanceLabel case final distance?)
                      Text(' · $distance',
                          key: Key('distance-${c.id}'),
                          maxLines: 1,
                          style: const TextStyle(
                              fontSize: 13, color: HuntrColors.muted)),
                    if (c.other.isNew && c.anonymous == null) ...[
                      const SizedBox(width: 8),
                      const NewBadge(),
                    ],
                    // where I'm the anonymous one: whom they see
                    if (c.anonymous case final a? when a.iAmAnonymous) ...[
                      const SizedBox(width: 8),
                      _MaskBadge(name: a.shownAs),
                    ],
                    // a guest chat (from my guest link)
                    if (c.guest case final g? when !g.iAmGuest) ...[
                      const SizedBox(width: 8),
                      const GuestTag(),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                if (c.pinned)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    // in the theme's accent
                    child: Icon(Icons.push_pin_rounded,
                        key: Key('pinned-${c.id}'),
                        size: 19,
                        color: HuntrColors.orange),
                  ),
                // a guest chat: how long it has (or that it ended)
                if (c.guest case final g?)
                  Text(
                      g.ended || !g.endsAt.isAfter(now)
                          ? 'Ended'
                          : '${g.endsAt.difference(now).inMinutes + 1}m left',
                      key: Key('guestTimeLeft-${c.id}'),
                      style: text.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: HuntrColors.muted))
                else if (last != null)
                  Text(timeLabel(last.sentAt, now),
                      style: text.labelSmall?.copyWith(
                          fontWeight:
                              unread ? FontWeight.w700 : FontWeight.w500,
                          color:
                              unread ? HuntrColors.orange : HuntrColors.muted)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                if (!typing && last != null && last.fromMe)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: last.read
                        ? Icon(Icons.done_all_rounded,
                            key: Key('lastRead'),
                            size: 16,
                            color: HuntrColors.orange)
                        : const Icon(Icons.done_rounded,
                            size: 16, color: HuntrColors.muted),
                  ),
                Expanded(
                  child: Text(
                    typing
                        ? 'typing…'
                        : last == null
                            ? 'Say hi'
                            : '${last.fromMe ? 'You: ' : ''}${last.preview}',
                    key: typing ? Key('typingRow-${c.id}') : null,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: typing
                          ? HuntrColors.orange
                          : unread
                              ? Colors.white
                              : HuntrColors.muted,
                      fontWeight:
                          typing || unread ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (unread) ...[
                  const SizedBox(width: 10),
                  UnreadCountPill(
                      key: Key('unread-${c.id}'), count: c.unreadCount),
                ],
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Pins (or unpins) a direct chat, telling how it went; back as it was if
/// it couldn't be saved.
Future<void> togglePinned(BuildContext context, MessagingState messaging,
    int conversationId, bool pinned) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await messaging.setPinned(conversationId, pinned);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          key: const Key('pinSaved'),
          content: Text(pinned ? 'Chat pinned' : 'Chat unpinned')));
  } catch (error) {
    messenger.showSnackBar(SnackBar(
        content: Text(error is BackendException
            ? error.message
            : pinned
                ? "The chat couldn't be pinned. Please try again."
                : "The chat couldn't be unpinned. Please try again.")));
  }
}
