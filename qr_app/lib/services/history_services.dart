import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/history_item.dart';

class HistoryService {
  static const _key = 'qr_history';
  static const _maxItems = 100;

  static Future<List<HistoryItem>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => HistoryItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<HistoryItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  // newest first
  static Future<void> add(HistoryItem item) async {
    final items = await load();
    // skip if same data and source as the latest entry
    if (items.isNotEmpty &&
        items.first.data == item.data &&
        items.first.source == item.source) {
      return;
    }
    items.insert(0, item);
    if (items.length > _maxItems) items.removeRange(_maxItems, items.length);
    await _save(items);
  }

  static Future<void> removeAt(int index) async {
    final items = await load();
    if (index < 0 || index >= items.length) return;
    items.removeAt(index);
    await _save(items);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}