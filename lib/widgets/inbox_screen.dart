import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/inbox_service.dart';
import 'feedback_form.dart';

// ─── File-private data model ────────────────────────────────────────────────

class _InboxEntry {
  const _InboxEntry({
    required this.review,
    required this.messages,
    required this.hasUnread,
  });

  final Map<String, dynamic> review;
  final List<Map<String, dynamic>> messages;
  final bool hasUnread;
}

// ─── InboxScreen ────────────────────────────────────────────────────────────

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  static const _base =
      'https://quiet-frog-6649.joshuadsouza069.workers.dev';

  List<_InboxEntry>? _entries;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ids = await InboxService.instance.getReviewIds();
      if (ids.isEmpty) {
        setState(() {
          _entries = [];
          _loading = false;
        });
        return;
      }
      final results = await Future.wait(ids.map(_fetchEntry));
      setState(() {
        _entries = results.whereType<_InboxEntry>().toList();
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Failed to load inbox.';
        _loading = false;
      });
    }
  }

  Future<_InboxEntry?> _fetchEntry(String id) async {
    try {
      final res = await http.get(Uri.parse('$_base/reviews/$id'));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final review = data['review'] as Map<String, dynamic>;
      final messages =
          (data['messages'] as List).cast<Map<String, dynamic>>();
      final lastSeen = await InboxService.instance.getLastSeen(id);
      return _InboxEntry(
        review: review,
        messages: messages,
        hasUnread: InboxService.instance.hasUnread(lastSeen, messages),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Inbox'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final entries = _entries!;
    if (entries.isEmpty) return const _EmptyState();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: entries.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) => _InboxTile(
          entry: entries[i],
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _ThreadScreen(entry: entries[i]),
              ),
            );
            _load(); // refresh unread state after returning
          },
        ),
      ),
    );
  }
}

// ─── Inbox list tile ────────────────────────────────────────────────────────

class _InboxTile extends StatelessWidget {
  const _InboxTile({required this.entry, required this.onTap});

  final _InboxEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final review = entry.review;
    final unread = entry.hasUnread;
    final rating = review['rating'] as int?;
    final message = review['message'] as String? ?? '';
    final createdAt = review['created_at'] as int? ?? 0;

    return InkWell(
      onTap: onTap,
      child: Container(
        color: unread
            ? scheme.primaryContainer.withValues(alpha: 0.25)
            : null,
        padding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 12),
              child: CircleAvatar(
                radius: 4,
                backgroundColor:
                    unread ? scheme.primary : Colors.transparent,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (rating != null) ...[
                        Text(
                          '★' * rating,
                          style: const TextStyle(
                              color: Colors.amber, fontSize: 12),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        _relativeDate(createdAt),
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(
                              color: scheme.onSurface
                                  .withValues(alpha: 0.5),
                            ),
                      ),
                      if (unread) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'New reply',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: scheme.onPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message.length > 80
                        ? '${message.substring(0, 80)}…'
                        : message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: unread
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                  ),
                  if (entry.messages.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${entry.messages.length} '
                        'repl${entry.messages.length == 1 ? 'y' : 'ies'}',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(
                              color: scheme.onSurface
                                  .withValues(alpha: 0.5),
                            ),
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: scheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Empty state ─────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 56,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No feedback sent yet',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'When you send feedback, your conversations with the team will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const FeedbackScreen(),
                ),
              ),
              child: const Text('Send feedback'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Thread screen ───────────────────────────────────────────────────────────

class _ThreadScreen extends StatefulWidget {
  const _ThreadScreen({required this.entry});

  final _InboxEntry entry;

  @override
  State<_ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<_ThreadScreen> {
  static const _base =
      'https://quiet-frog-6649.joshuadsouza069.workers.dev';

  late _InboxEntry _entry;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
    _markSeen(_entry.messages);
  }

  Future<void> _markSeen(List<Map<String, dynamic>> messages) async {
    if (messages.isEmpty) return;
    final latest = messages
        .map((m) => m['created_at'] as int? ?? 0)
        .reduce((a, b) => a > b ? a : b);
    await InboxService.instance
        .markSeen(_entry.review['id'] as String, latest);
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final id = _entry.review['id'] as String;
      final res = await http.get(Uri.parse('$_base/reviews/$id'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final messages =
            (data['messages'] as List).cast<Map<String, dynamic>>();
        final updated = _InboxEntry(
          review: data['review'] as Map<String, dynamic>,
          messages: messages,
          hasUnread: false,
        );
        setState(() => _entry = updated);
        await _markSeen(messages);
      }
    } finally {
      setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Feedback'),
        actions: [
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _refresh,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Bubble(
                  body: _entry.review['message'] as String? ?? '',
                  isUser: true,
                  millis: _entry.review['created_at'] as int? ?? 0,
                  rating: _entry.review['rating'] as int?,
                ),
                ..._entry.messages.map(
                  (m) => _Bubble(
                    body: m['body'] as String? ?? '',
                    isUser: false,
                    millis: m['created_at'] as int? ?? 0,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(
                top: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Text(
              'Replies from the team will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.45),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Chat bubble ─────────────────────────────────────────────────────────────

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.body,
    required this.isUser,
    required this.millis,
    this.rating,
  });

  final String body;
  final bool isUser;
  final int millis;
  final int? rating;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              mainAxisAlignment: isUser
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: [
                if (!isUser) ...[
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: scheme.secondaryContainer,
                    child: Icon(
                      Icons.support_agent,
                      size: 12,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  isUser ? 'You' : 'LAYMARKS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                ),
                const SizedBox(width: 6),
                Text(
                  _relativeDate(millis),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.4),
                      ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rating != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '★' * rating!,
                        style: const TextStyle(
                            color: Colors.amber, fontSize: 14),
                      ),
                    ),
                  Text(
                    body,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(
                          color: isUser
                              ? scheme.onPrimary
                              : scheme.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Shared helper ───────────────────────────────────────────────────────────

String _relativeDate(int millis) {
  if (millis == 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  final diff = DateTime.now().difference(dt);
  if (diff.inDays == 0) {
    if (diff.inHours == 0) {
      return diff.inMinutes < 1 ? 'just now' : '${diff.inMinutes}m ago';
    }
    return '${diff.inHours}h ago';
  }
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${dt.day}/${dt.month}/${dt.year}';
}
