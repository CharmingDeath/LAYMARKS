import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class InboxService {
  InboxService._();
  static final instance = InboxService._();

  static const _reviewIdsKey = 'review_ids';
  static const _lastSeenPrefix = 'inbox_last_seen_';

  Future<List<String>> getReviewIds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_reviewIdsKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<String>();
  }

  Future<void> addReviewId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await getReviewIds();
    if (!ids.contains(id)) {
      ids.insert(0, id); // newest first
      await prefs.setString(_reviewIdsKey, jsonEncode(ids));
    }
  }

  Future<int> getLastSeen(String reviewId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('$_lastSeenPrefix$reviewId') ?? 0;
  }

  Future<void> markSeen(String reviewId, int timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_lastSeenPrefix$reviewId', timestamp);
  }

  bool hasUnread(int lastSeen, List<dynamic> messages) =>
      messages.any((m) => (m['created_at'] as int? ?? 0) > lastSeen);
}
