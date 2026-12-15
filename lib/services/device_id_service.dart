import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

class DeviceIdService {
  DeviceIdService._();
  static final instance = DeviceIdService._();

  static const _key = 'device_user_id';
  String? _cached;

  Future<String> get userId async {
    if (_cached != null) return _cached!;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    if (stored != null && stored.isNotEmpty) {
      _cached = stored;
      return stored;
    }
    final id = _uuid();
    await prefs.setString(_key, id);
    _cached = id;
    return id;
  }

  String _uuid() {
    final rng = Random.secure();
    final b = List<int>.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variant
    String hex(List<int> s) =>
        s.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
    return '${hex(b.sublist(0, 4))}-${hex(b.sublist(4, 6))}-'
        '${hex(b.sublist(6, 8))}-${hex(b.sublist(8, 10))}-'
        '${hex(b.sublist(10))}';
  }
}
