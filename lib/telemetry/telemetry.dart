import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/data/migration.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Random per-install id (UUID v4), not linked to the advertising id. Kept
/// from the old app when present (SPEC-APP §11). The server only stores an HMAC.
class InstallationId {
  static String get(SharedPreferences prefs) {
    final existing = prefs.getString(Migration.kInstallationId);
    if (existing != null && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(existing)) return existing;
    final id = const Uuid().v4();
    unawaited(prefs.setString(Migration.kInstallationId, id));
    return id;
  }
}

/// One anonymous session summary (SPEC-ADHUB §6). Ad counters are the delta
/// since the previous summary of the same process, so nothing is counted twice.
class SessionSummary {
  final String date;
  final int versionCode;
  final String country;
  final String lang;
  final String firstOpenDate;
  final Map<String, Map<String, int>> ads;
  final int attempts;

  const SessionSummary({
    required this.date,
    required this.versionCode,
    required this.country,
    required this.lang,
    required this.firstOpenDate,
    required this.ads,
    this.attempts = 0,
  });

  bool sameBucket(SessionSummary o) =>
      date == o.date && versionCode == o.versionCode && country == o.country && lang == o.lang && firstOpenDate == o.firstOpenDate;

  SessionSummary merge(SessionSummary o) {
    final merged = <String, Map<String, int>>{};
    for (final f in {...ads.keys, ...o.ads.keys}) {
      final a = ads[f] ?? const {};
      final b = o.ads[f] ?? const {};
      merged[f] = {for (final k in const ['req', 'show', 'fail']) k: (a[k] ?? 0) + (b[k] ?? 0)};
    }
    return SessionSummary(date: date, versionCode: versionCode, country: country, lang: lang, firstOpenDate: firstOpenDate, ads: merged, attempts: attempts);
  }

  SessionSummary withAttempts(int n) =>
      SessionSummary(date: date, versionCode: versionCode, country: country, lang: lang, firstOpenDate: firstOpenDate, ads: ads, attempts: n);

  /// Wire format (no internal fields).
  Map<String, dynamic> toPayload() => {
        'date': date,
        'app_version_code': versionCode,
        'country': country,
        'lang': lang,
        'first_open_date': firstOpenDate,
        'ads': ads,
      };

  Map<String, dynamic> toJson() => {...toPayload(), 'attempts': attempts};

  factory SessionSummary.fromJson(Map<String, dynamic> j) => SessionSummary(
        date: j['date'] as String,
        versionCode: j['app_version_code'] as int,
        country: j['country'] as String,
        lang: j['lang'] as String,
        firstOpenDate: j['first_open_date'] as String,
        ads: (j['ads'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as Map<String, dynamic>).map((k2, v2) => MapEntry(k2, v2 as int)))),
        attempts: j['attempts'] as int? ?? 0,
      );
}

/// Local queue + sender. Sent for every user when `telemetry.enabled` (decided
/// by the Owner: anonymous, not used for ads). Entries older than 7 days or
/// tried 3 times are dropped. Never throws, never blocks the UI.
class Telemetry {
  static const kQueue = 'telemetry_queue_v1';
  static const maxAgeDays = 7;
  static const maxAttempts = 3;
  static const batchSize = 20;
  static const maxQueue = 200;

  final SharedPreferences prefs;
  final Dio dio;
  final Now now;
  final String appCode;
  final String platform;

  Future<void>? _sending;

  Telemetry({required this.prefs, required this.appCode, required this.platform, Dio? dio, Now? now, Duration timeout = const Duration(seconds: 10)})
      : dio = dio ??
            Dio(BaseOptions(
              connectTimeout: timeout,
              sendTimeout: timeout,
              receiveTimeout: timeout,
              validateStatus: (_) => true,
              contentType: 'application/json',
            )),
        now = now ?? DateTime.now;

  List<SessionSummary> get queue {
    final raw = prefs.getString(kQueue);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>().map(SessionSummary.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<SessionSummary> q) => prefs.setString(kQueue, jsonEncode(q.map((e) => e.toJson()).toList()));

  /// Adds a summary, merging it into the last unsent entry of the same bucket.
  Future<void> enqueue(SessionSummary s) async {
    final q = queue;
    if (q.isNotEmpty && q.last.attempts == 0 && q.last.sameBucket(s)) {
      q[q.length - 1] = q.last.merge(s);
    } else {
      q.add(s);
    }
    await _save(q.length > maxQueue ? q.sublist(q.length - maxQueue) : q);
  }

  List<SessionSummary> _prune(List<SessionSummary> q) {
    final oldest = dayKey(now().subtract(const Duration(days: maxAgeDays)));
    return q.where((e) => e.attempts < maxAttempts && e.date.compareTo(oldest) >= 0).toList();
  }

  /// Sends the queue in batches of ≤ 20. 204 → removed; 400 → dropped (would
  /// never succeed); anything else → kept with attempts + 1.
  Future<void> send({required bool enabled, required String endpoint, required String installationId}) {
    return _sending ??= _send(enabled, endpoint, installationId).whenComplete(() => _sending = null);
  }

  Future<void> _send(bool enabled, String endpoint, String iid) async {
    var q = _prune(queue);
    if (!enabled || q.isEmpty) {
      await _save(q);
      return;
    }
    final uri = Uri.tryParse(endpoint);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) return;
    final remaining = <SessionSummary>[];
    for (var i = 0; i < q.length; i += batchSize) {
      final batch = q.sublist(i, i + batchSize > q.length ? q.length : i + batchSize);
      int? status;
      try {
        final res = await dio.postUri<dynamic>(uri, data: jsonEncode({
          'app': appCode,
          'platform': platform,
          'iid': iid,
          'sessions': batch.map((e) => e.toPayload()).toList(),
        }));
        status = res.statusCode;
      } catch (_) {
        status = null;
      }
      if (status == 204 || status == 200 || status == 400) continue;
      remaining.addAll(batch.map((e) => e.withAttempts(e.attempts + 1)));
      if (status == 429) {
        // Rate limited: keep the rest for later without spending attempts.
        remaining.addAll(q.sublist(i + batch.length));
        break;
      }
    }
    await _save(_prune(remaining));
  }
}
