import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services.dart';

/// The user's budget. Saved on this phone first (so it always works, even offline or if the server
/// rules block it) and mirrored to Firestore (`users/<uid>/settings/budget`) so it follows the account.
class BudgetStore {
  /// {'monthly': paise, 'cats': {category: paise}}
  static final data = ValueNotifier<Map<String, dynamic>>({'monthly': 0, 'cats': <String, dynamic>{}});
  static StreamSubscription? _sub;

  static int get monthly => ((data.value['monthly'] ?? 0) as num).toInt();
  static Map<String, int> get cats => {for (final e in ((data.value['cats'] ?? {}) as Map).entries) e.key as String: (e.value as num).toInt()};

  static String get _key => 'budget_${Db.uid}';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw != null) {
      try {
        data.value = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    _sub?.cancel();
    // Adopt what is stored on the account (another device, or a previous install).
    _sub = Db.budgetDoc.snapshots().listen((d) {
      final m = d.data();
      if (m == null || ((m['monthly'] ?? 0) == 0 && ((m['cats'] ?? {}) as Map).isEmpty)) return;
      final remote = {'monthly': m['monthly'] ?? 0, 'cats': Map<String, dynamic>.from((m['cats'] ?? {}) as Map)};
      if (jsonEncode(remote) != jsonEncode(data.value)) {
        data.value = remote;
        p.setString(_key, jsonEncode(remote));
      }
    }, onError: (_) {});
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
    data.value = {'monthly': 0, 'cats': <String, dynamic>{}};
  }

  /// Values in paise. A value of 0 removes that limit.
  static Future<void> save({int? monthly, Map<String, int>? cats}) async {
    final next = {'monthly': monthly ?? BudgetStore.monthly, 'cats': <String, dynamic>{...(cats ?? BudgetStore.cats)}};
    data.value = next;
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(next));
    Db.saveBudget(monthly: next['monthly'] as int, cats: {for (final e in (next['cats'] as Map).entries) e.key as String: (e.value as num).toInt()});
  }
}
