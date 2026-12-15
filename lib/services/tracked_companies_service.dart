import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A company the user has chosen to track.
class TrackedCompany {
  const TrackedCompany({required this.symbol, required this.name});

  final String symbol;
  final String name;

  Map<String, dynamic> toJson() => {'symbol': symbol, 'name': name};

  factory TrackedCompany.fromJson(Map<String, dynamic> json) => TrackedCompany(
    symbol: (json['symbol'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
  );
}

/// Stores the user's list of tracked companies on the device.
///
/// The app only fetches data for these companies, and only when the user
/// opens a screen or taps refresh. There is no background or live updating.
class TrackedCompaniesService {
  TrackedCompaniesService._();
  static final instance = TrackedCompaniesService._();

  static const _key = 'tracked_companies';

  final ValueNotifier<List<TrackedCompany>> companies =
      ValueNotifier<List<TrackedCompany>>(const []);

  List<String> get symbols => companies.value.map((c) => c.symbol).toList();

  bool isTracked(String symbol) =>
      companies.value.any((c) => c.symbol == symbol.toUpperCase());

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      companies.value = decoded
          .whereType<Map<String, dynamic>>()
          .map(TrackedCompany.fromJson)
          .where((c) => c.symbol.isNotEmpty)
          .toList();
    } catch (_) {
      companies.value = const [];
    }
  }

  Future<void> add(String symbol, String name) async {
    final s = symbol.trim().toUpperCase();
    if (s.isEmpty || isTracked(s)) return;
    companies.value = [
      ...companies.value,
      TrackedCompany(symbol: s, name: name.trim().isEmpty ? s : name.trim()),
    ];
    await _save();
  }

  Future<void> remove(String symbol) async {
    final s = symbol.toUpperCase();
    companies.value = companies.value.where((c) => c.symbol != s).toList();
    await _save();
  }

  Future<void> toggle(String symbol, String name) =>
      isTracked(symbol) ? remove(symbol) : add(symbol, name);

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(companies.value.map((c) => c.toJson()).toList()),
    );
  }
}
