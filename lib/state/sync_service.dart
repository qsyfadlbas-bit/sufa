import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../data/models.dart';
import '../data/queries.dart';
import '../data/store.dart';
import '../data/sync.dart';

/// حالة نشر المنيو كما تُعرض لصاحب المطعم
enum PublishPhase { idle, saving, saved, error }

/// المزامنة مع الموقع — ما يجعل رمز QR يعمل على جوال الزبون.
/// المقابل لـ src/lib/data/sync.ts في الموقع، وتكلّم واجهة الخادم نفسها
/// (src/app/api/sync).
///
///  • جهاز المالك ينشر نسخة المنيو بعد كل تعديل (بعد ثانية ونصف من آخر
///    تغيير)، ويرفع الصور التي تنقص الخادم فقط، ويعيد المحاولة كل ٢٠ ثانية
///    إن انقطع الاتصال.
///  • كل ٥ ثوانٍ يسحب الطلبات التي أرسلها الزبائن من جوالاتهم، فتظهر في
///    شاشة الطلبات بنغمتها كأي طلب. وحين يحرّك الكاشير طلبًا أو يؤكّد دفعه
///    يُرسل التغيير، فيراه الزبون في صفحة المتابعة.
///
/// مفتاح المطعم السري يُنشأ على جهاز المالك أول مرة ويُحفظ في بيانات المطعم
/// (DB.syncKeys)، فينتقل معها في النسخة الاحتياطية. من يملكه يملك نشر هذا
/// الرابط وقراءة طلباته.
class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  SyncService(this._store, {http.Client? client, String siteUrl = AppConfig.siteUrl})
    : _client = client ?? http.Client(),
      _api = '$siteUrl/api/sync',
      enabled = true;

  /// بلا شبكة — للاختبارات، ولما لا يحتاج المزامنة
  SyncService.disabled(this._store) : _client = null, _api = '', enabled = false;

  final DataStore _store;
  final http.Client? _client;
  final String _api;
  final bool enabled;

  static const _publishDelay = Duration(milliseconds: 1500);
  static const _retryDelay = Duration(seconds: 20);
  static const _pollEvery = Duration(seconds: 5);

  PublishPhase phase = PublishPhase.idle;
  String? error;

  bool _started = false;
  bool _foreground = true;

  /// مطعم الجلسة الذي يُزامَن الآن (null: لا جلسة، أو المطعم التجريبي، أو المشرف)
  String? _restaurantId;
  bool _owner = false;

  /// يبدأ الاستماع لتعديلات البيانات ولخروج التطبيق إلى الخلفية
  void start() {
    if (!enabled || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_onData);
    _onData();
  }

  @override
  void dispose() {
    if (_started) {
      _store.removeListener(_onData);
      WidgetsBinding.instance.removeObserver(this);
    }
    _publishTimer?.cancel();
    _pollTimer?.cancel();
    _client?.close();
    super.dispose();
  }

  void _onData() {
    final db = _store.db;
    _sweepOrphans(db);
    final profile = getSessionProfile(db);
    final restaurant = profile == null ? null : getRestaurantById(db, profile.restaurantId);
    final id = restaurant == null || restaurant.id == demoRestaurantId || profile!.role == Role.admin
        ? null
        : restaurant.id;

    if (id != _restaurantId) {
      _restaurantId = id;
      _lastSent = null;
      _publishTimer?.cancel();
      _resetInbox();
      _setPhase(PublishPhase.idle);
    }
    if (id == null) return;

    _owner = profile!.role == Role.owner;
    if (_owner) _schedulePublish();
    _ensurePolling();
    _push();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // inactive عابر (سحب شريط الإشعارات): لا يوقف السحب
    if (state == AppLifecycleState.resumed) {
      if (_foreground) return;
      _foreground = true;
      _ensurePolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _setPhase(PublishPhase next, [String? message]) {
    if (phase == next && error == message) return;
    phase = next;
    error = message;
    notifyListeners();
  }

  /* ===================== مفاتيح المطاعم ===================== */

  String? _keyFor(String restaurantId) => _store.db.syncKeys[restaurantId]?.key;

  void _saveKey(String restaurantId, SyncKey? entry) {
    _store.mutate((draft) {
      if (entry == null) {
        draft.syncKeys.remove(restaurantId);
      } else {
        draft.syncKeys[restaurantId] = entry;
      }
    });
  }

  /// مفتاح المطعم، يُنشأ أول مرة ويُحفظ على الجهاز قبل أي نشر: مفتاح ضاع بعد
  /// نشره يحجز الرابط عن صاحبه.
  Future<SyncKey> _ensureKey(String restaurantId) async {
    final current = _store.db.syncKeys[restaurantId];
    if (current != null) return current;
    final random = Random.secure();
    final entry = SyncKey(key: List.generate(24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join());
    _saveKey(restaurantId, entry);
    await _store.flush();
    return entry;
  }

  /* ===================== الاتصال ===================== */

  Future<_Reply> _request(String method, String path, {String? key, Object? json, String? text}) async {
    final client = _client;
    if (client == null) return const _Reply.fail(0, 'المزامنة متوقفة');
    try {
      final request = http.Request(method, Uri.parse('$_api$path'));
      if (key != null) request.headers['x-sync-key'] = key;
      if (json != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(json);
      } else if (text != null) {
        request.headers['Content-Type'] = 'text/plain';
        request.body = text;
      }
      final response = await http.Response.fromStream(
        await client.send(request).timeout(const Duration(seconds: 30)),
      ).timeout(const Duration(seconds: 60));
      Map<String, Object?> body = const {};
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, Object?>) body = decoded;
      } catch (_) {
        // ردّ ليس JSON (صفحة خطأ من وسيط مثلًا)
      }
      if (response.statusCode >= 200 && response.statusCode < 300 && body['ok'] == true) return _Reply.ok(body);
      final message = body['error'];
      return _Reply.fail(response.statusCode, message is String ? message : 'تعذّر الاتصال بالخادم');
    } catch (_) {
      return const _Reply.fail(0, 'لا يوجد اتصال بالإنترنت');
    }
  }

  /* ===================== نشر المنيو ===================== */

  Timer? _publishTimer;
  String? _lastSent;
  bool _publishing = false;

  /// بصمات الصور المحسوبة — الصورة نفسها لا تُعاد بصمتها مع كل نشر
  final _hashes = <String, String>{};

  String _hash(String dataUrl) {
    final known = _hashes[dataUrl];
    if (known != null) return known;
    if (_hashes.length > 400) _hashes.clear();
    return _hashes[dataUrl] = sha256.convert(utf8.encode(dataUrl)).toString();
  }

  void _schedulePublish([Duration delay = _publishDelay]) {
    _publishTimer?.cancel();
    _publishTimer = Timer(delay, _publish);
  }

  /// يعيد النشر فورًا — زر «أعد المحاولة»
  void publishNow() {
    _lastSent = null;
    _schedulePublish(Duration.zero);
  }

  Future<void> _publish() async {
    final id = _restaurantId;
    if (id == null || !_owner || _publishing) return;
    final snapshot = buildSnapshot(_store.db, id);
    if (snapshot == null) return;
    final body = jsonEncode(snapshot);
    if (body == _lastSent) return;
    final slug = (snapshot['restaurant']! as Map<String, Object?>)['slug']! as String;
    if (!isPublishableSlug(slug)) {
      _setPhase(PublishPhase.error, 'رابط المطعم غير متاح للنشر. غيّره من الإعدادات.');
      return;
    }

    _publishing = true;
    _setPhase(PublishPhase.saving);
    final failure = await _send(id, slug, snapshot);
    _publishing = false;
    if (_restaurantId != id) return;
    if (failure == null) {
      _lastSent = body;
      _setPhase(PublishPhase.saved);
      _schedulePublish(); // تعديل وصل أثناء النشر
    } else {
      _setPhase(PublishPhase.error, failure);
      _schedulePublish(_retryDelay);
    }
  }

  /// ينشر المنيو بلا صوره، ثم يرفع ما ينقص الخادم منها. null عند النجاح.
  Future<String?> _send(String restaurantId, String slug, Map<String, Object?> snapshot) async {
    final entry = await _ensureKey(restaurantId);
    final path = '/${Uri.encodeComponent(slug)}';
    final published = extractImages(snapshot, _hash);
    final reply = await _request(
      'PUT',
      path,
      key: entry.key,
      json: {'data': published.snapshot, 'previous_slug': entry.slug != null && entry.slug != slug ? entry.slug : null},
    );
    if (!reply.ok) return reply.error;
    if (entry.slug != slug && _store.db.syncKeys.containsKey(restaurantId)) {
      _saveKey(restaurantId, SyncKey(key: entry.key, slug: slug));
    }

    final missing = reply.body['missing'];
    for (final hash in missing is List ? missing.whereType<String>() : const <String>[]) {
      final dataUrl = published.images[hash];
      if (dataUrl == null) continue;
      final upload = await _request('PUT', '$path/images/$hash', key: entry.key, text: dataUrl);
      if (!upload.ok) return 'تعذّر رفع صورة: ${upload.error}';
    }
    return null;
  }

  /* ===================== إزالة منيو مطعم محذوف ===================== */

  /// آخر محاولة إزالة لكل مفتاح يتيم — لا تتكرّر أكثر من مرة في الدقيقة
  final _sweptAt = <String, DateTime>{};

  /// مفتاح بقي لمطعم لم يعد على الجهاز (حذف المالك حسابه، أو حذف المشرف
  /// المطعم) يعني منيو منشورًا لا صاحب له: يُزال من الخادم ثم يُنسى المفتاح.
  /// إن لم يوجد اتصال تُعاد المحاولة مع التعديلات التالية أو عند فتح التطبيق.
  void _sweepOrphans(DB db) {
    for (final MapEntry(key: restaurantId, value: entry) in db.syncKeys.entries.toList()) {
      if (db.restaurants.any((r) => r.id == restaurantId)) continue;
      final slug = entry.slug;
      if (slug == null) {
        _saveKey(restaurantId, null); // لم يُنشر قط
        continue;
      }
      final last = _sweptAt[restaurantId];
      if (last != null && DateTime.now().difference(last) < const Duration(minutes: 1)) continue;
      _sweptAt[restaurantId] = DateTime.now();
      unawaited(
        _request('DELETE', '/${Uri.encodeComponent(slug)}', key: entry.key).then((reply) {
          if (reply.ok || reply.status == 404) _saveKey(restaurantId, null);
        }),
      );
    }
  }

  /* ===================== صندوق الطلبات ===================== */

  Timer? _pollTimer;
  String? _cursor;
  bool _pulling = false;

  /// آخر حالة يعرفها الخادم لكل طلب — الفرق عنها تعديل محلي يُرسَل
  final _serverStamp = <String, String>{};

  /// طلبات أُرسل تعديلها ولم يردّ الخادم بعد
  final _pending = <String>{};

  void _resetInbox() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _cursor = null;
    _serverStamp.clear();
    _pending.clear();
  }

  void _ensurePolling() {
    if (!_foreground || _restaurantId == null || _pollTimer != null) return;
    _pollTimer = Timer.periodic(_pollEvery, (_) => pullOrders());
    unawaited(pullOrders());
  }

  /// يسحب ما تغيّر من طلبات الزبائن منذ آخر سحب
  Future<void> pullOrders() async {
    final id = _restaurantId;
    if (id == null || _pulling) return;
    // قبل أول نشر لا يعرف الخادم المطعم بعد، فلا طلبات تُسحب
    final entry = _store.db.syncKeys[id];
    final key = entry?.slug == null ? null : entry!.key;
    final slug = getRestaurantById(_store.db, id)?.slug;
    if (key == null || slug == null) return;
    _pulling = true;
    try {
      // ردّ ممتلئ (more) يعني أن وراءه المزيد: نسحب حتى نلحق بالخادم
      for (var page = 0; page < 20; page++) {
        final since = _cursor;
        final query = since == null ? '' : '?since=${Uri.encodeQueryComponent(since)}';
        final reply = await _request('GET', '/${Uri.encodeComponent(slug)}/orders$query', key: key);
        if (!reply.ok || _restaurantId != id) return;
        // تعديل محلي لم يصل الخادم بعد لا يُستبدل بنسخة الخادم القديمة
        final fresh = [
          for (final o in _mapsOf(reply.body['orders']))
            if (o['id'] is String && !_pending.contains(o['id'])) o,
        ];
        for (final o in fresh) {
          _serverStamp[o['id']! as String] = _stampOf(o);
        }
        if (fresh.isNotEmpty) _store.mutate((draft) => mergeRemoteOrders(draft, id, fresh));
        final cursor = reply.body['cursor'];
        if (cursor is String) _cursor = cursor;
        if (reply.body['more'] != true) break;
      }
    } finally {
      _pulling = false;
    }
    _push(); // تعديل فشل إرساله يُعاد مع كل سحب
  }

  void _push() {
    final id = _restaurantId;
    if (id == null) return;
    final key = _keyFor(id);
    final slug = getRestaurantById(_store.db, id)?.slug;
    if (key == null || slug == null) return;
    for (final order in _store.db.orders) {
      if (order.restaurantId != id || !order.id.startsWith(remoteOrderPrefix)) continue;
      final known = _serverStamp[order.id];
      final local = orderStamp(order.status, order.paymentStatus);
      if (known == null || known == local || _pending.contains(order.id)) continue;
      _pending.add(order.id);
      unawaited(
        _request(
          'PATCH',
          '/${Uri.encodeComponent(slug)}/orders/${Uri.encodeComponent(order.id)}',
          key: key,
          json: {'status': order.status.wire, 'payment_status': order.paymentStatus.wire},
        ).then((reply) {
          _pending.remove(order.id);
          final saved = reply.body['order'];
          if (reply.ok && saved is Map<String, Object?>) {
            _serverStamp[order.id] = _stampOf(saved);
          } else if (reply.status == 404) {
            _serverStamp[order.id] = local; // لم يعد على الخادم: لا فائدة من إعادة المحاولة
          }
        }),
      );
    }
  }

  static List<Map<String, Object?>> _mapsOf(Object? value) => value is List
      ? [
          for (final v in value)
            if (v is Map<String, Object?>) v,
        ]
      : const [];

  static String _stampOf(Map<String, Object?> order) =>
      orderStamp(OrderStatus.parse(order['status']), PaymentStatus.parse(order['payment_status']));
}

class _Reply {
  const _Reply.ok(this.body) : ok = true, status = 200, error = null;
  const _Reply.fail(this.status, this.error) : ok = false, body = const {};

  final bool ok;
  final int status;
  final String? error;
  final Map<String, Object?> body;
}
