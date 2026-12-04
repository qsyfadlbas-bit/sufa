// المزامنة مع الموقع: النسخة المنشورة من المنيو، ودمج طلبات الزبائن، وخدمة
// المزامنة كاملة أمام خادم وهمي (MockClient) يتصرّف كمسارات src/app/api/sync.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sufra/data/models.dart';
import 'package:sufra/data/mutations.dart';
import 'package:sufra/data/queries.dart';
import 'package:sufra/data/store.dart';
import 'package:sufra/data/sync.dart';
import 'package:sufra/state/sync_service.dart';

const _password = 'kalimat-sirr-77';
const _photo = 'data:image/jpeg;base64,c3VmcmEtdGlra2E=';

/// مطعم جديد بحساب مالك مسجّل الدخول، وطبق بصورة
({DataStore store, String restaurantId}) _restaurant() {
  final store = DataStore.memory();
  final signed = store.signUp(
    const SignUpInput(
      ownerName: 'حيدر',
      restaurantName: 'ركن البصرة',
      phone: '07801231234',
      password: _password,
      slug: 'rkn-bsrh',
    ),
  );
  final id = signed.data!;
  final category = store.db.categories.firstWhere((c) => c.restaurantId == id);
  store.addDish(id, categoryId: category.id, name: 'تكة لحم', price: 10000, imageUrl: _photo);
  store.addTablesBulk(id, 2);
  return (store: store, restaurantId: id);
}

/// طلب كما يرسله الخادم: الطلب وبنوده وخياراتها في كائن واحد
Map<String, Object?> _remoteOrder(String restaurantId, {String status = 'new', String id = 'ordr_abc123'}) => {
  'id': id,
  'restaurant_id': restaurantId,
  'order_number': 1004,
  'type': 'pickup',
  'table_id': null,
  'table_label': null,
  'customer_name': 'علي',
  'customer_phone': '07701234567',
  'address': '',
  'note': '',
  'status': status,
  'subtotal': 20000,
  'tax_amount': 0,
  'delivery_fee': 0,
  'total': 20000,
  'currency': 'IQD',
  'payment_method': 'cash',
  'payment_status': 'unpaid',
  'created_at': '2026-12-04T10:00:00.000Z',
  'updated_at': '2026-12-04T10:00:00.000Z',
  'items': [
    {
      'id': 'oi_$id',
      'order_id': id,
      'dish_id': 'dish_x',
      'dish_name': 'تكة لحم',
      'unit_price': 10000,
      'qty': 2,
      'note': '',
      'line_total': 20000,
      'options': [
        {'id': 'oio_$id', 'order_item_id': 'oi_$id', 'option_name': 'حار', 'price_delta': 0},
      ],
    },
  ],
};

void main() {
  group('النسخة المنشورة', () {
    test('بلا حسابات ولا كلمات مرور ولا اسم المالك، وفيها ما يحتاجه الزبون', () {
      final (:store, :restaurantId) = _restaurant();
      final snapshot = buildSnapshot(store.db, restaurantId)!;
      final text = jsonEncode(snapshot);
      expect(text.contains(_password), isFalse);
      expect(text.contains('حيدر'), isFalse);
      expect(snapshot.containsKey('profiles'), isFalse);
      expect((snapshot['restaurant']! as Map)['slug'], 'rkn-bsrh');
      expect((snapshot['dishes']! as List).length, 1);
      expect((snapshot['tables']! as List).length, 2);
      expect(snapshot['seq'], 1000);
    });

    test('المطعم التجريبي لا يُنشر، وروابط الموقع محجوزة', () {
      expect(buildSnapshot(DataStore.memory().db, demoRestaurantId), isNull);
      expect(isPublishableSlug('rkn-bsrh'), isTrue);
      expect(isPublishableSlug('al-rukn'), isFalse);
      expect(isPublishableSlug('dashboard'), isFalse);
      expect(isPublishableSlug('Rkn Bsrh'), isFalse);
    });

    test('الصورة تُستبدل بمرجع بصمتها، وتبقى لتُرفع منفصلة', () {
      final (:store, :restaurantId) = _restaurant();
      final hash = sha256.convert(utf8.encode(_photo)).toString();
      final (:snapshot, :images) = extractImages(
        buildSnapshot(store.db, restaurantId)!,
        (url) => sha256.convert(utf8.encode(url)).toString(),
      );
      expect(((snapshot['dishes']! as List).single as Map)['image_url'], 'img:$hash');
      expect(images, {hash: _photo});
      // الأصل لا يُمسّ: الجهاز يبقى يعرض صورته المحفوظة
      expect(store.db.dishes.singleWhere((d) => d.restaurantId == restaurantId).imageUrl, _photo);
    });
  });

  group('طلبات الخادم في بيانات الجهاز', () {
    test('تُضاف ببنودها، وتُستبدل عند التحديث، ويتقدّم عدّاد الأرقام', () {
      final (:store, :restaurantId) = _restaurant();
      store.mutate((d) => mergeRemoteOrders(d, restaurantId, [_remoteOrder(restaurantId)]));
      final order = getOrderWithItems(store.db, 'ordr_abc123')!;
      expect(order.items.single.options.single.optionName, 'حار');
      expect(store.db.orderSeq[restaurantId], 1004);

      store.mutate((d) => mergeRemoteOrders(d, restaurantId, [_remoteOrder(restaurantId, status: 'ready')]));
      expect(store.db.orders.where((o) => o.id == 'ordr_abc123').single.status, OrderStatus.ready);
      expect(store.db.orderItems.where((i) => i.orderId == 'ordr_abc123').length, 1);
      expect(store.db.orderItemOptions.where((o) => o.orderItemId == 'oi_ordr_abc123').length, 1);
    });

    test('طلب لمطعم آخر يُتجاهل', () {
      final (:store, :restaurantId) = _restaurant();
      store.mutate((d) => mergeRemoteOrders(d, restaurantId, [_remoteOrder('rest_other')]));
      expect(store.db.orders.any((o) => o.id == 'ordr_abc123'), isFalse);
    });

    test('مفتاح النشر ينتقل مع النسخة الاحتياطية', () {
      final (:store, :restaurantId) = _restaurant();
      store.mutate((d) => d.syncKeys[restaurantId] = const SyncKey(key: 'ab12', slug: 'rkn-bsrh'));
      final copy = DataStore.memory()..importJson(store.exportJson());
      expect(copy.db.syncKeys[restaurantId]?.key, 'ab12');
      expect(copy.db.syncKeys[restaurantId]?.slug, 'rkn-bsrh');
    });
  });

  testWidgets('خدمة المزامنة: نشر ورفع صورة وسحب طلب وإرسال حالته وإزالة المنيو مع الحساب', (tester) async {
    final (:store, :restaurantId) = _restaurant();
    final photoHash = sha256.convert(utf8.encode(_photo)).toString();
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      Object reply = {'ok': true};
      if (request.method == 'PUT' && !path.contains('/images/')) {
        reply = {
          'ok': true,
          'missing': [photoHash],
        };
      } else if (request.method == 'GET' && path.endsWith('/orders')) {
        final first = request.url.queryParameters['since'] == null;
        reply = {
          'ok': true,
          'orders': first ? [_remoteOrder(restaurantId)] : [],
          'cursor': '7',
          'more': false,
        };
      } else if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        reply = {'ok': true, 'order': _remoteOrder(restaurantId, status: body['status']! as String)};
      }
      return http.Response(jsonEncode(reply), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

    final sync = SyncService(store, client: client, siteUrl: 'https://sufra.test')..start();
    expect(sync.phase, PublishPhase.idle);

    // ١. بعد ثانية ونصف من آخر تعديل: المنيو يُنشر بلا صوره، ثم تُرفع الصورة الناقصة
    await tester.pump(const Duration(seconds: 2));
    final put = requests.firstWhere((r) => r.method == 'PUT' && r.url.path == '/api/sync/rkn-bsrh');
    final key = put.headers['x-sync-key']!;
    expect(RegExp(r'^[a-f0-9]{48}$').hasMatch(key), isTrue);
    final data = (jsonDecode(put.body) as Map<String, Object?>)['data']! as Map<String, Object?>;
    expect(((data['dishes']! as List).single as Map)['image_url'], 'img:$photoHash');
    expect(put.body.contains(_password), isFalse);
    final upload = requests.singleWhere((r) => r.url.path == '/api/sync/rkn-bsrh/images/$photoHash');
    expect(upload.body, _photo);
    expect(upload.headers['x-sync-key'], key);
    expect(sync.phase, PublishPhase.saved);
    // المفتاح محفوظ في بيانات المطعم نفسها (ينتقل مع النسخة الاحتياطية)
    expect(store.db.syncKeys[restaurantId]?.key, key);

    // ٢. لا تعديل جديد = لا نشر جديد
    final putsBefore = requests.where((r) => r.method == 'PUT').length;
    await tester.pump(const Duration(seconds: 2));
    expect(requests.where((r) => r.method == 'PUT').length, putsBefore);

    // ٣. السحب الدوري يجلب طلب الزبون إلى شاشة الطلبات
    await tester.pump(const Duration(seconds: 5));
    expect(store.db.orders.any((o) => o.id == 'ordr_abc123'), isTrue);
    final pull = requests.lastWhere((r) => r.method == 'GET');
    expect(pull.headers['x-sync-key'], key);

    // ٤. الكاشير يحرّك الطلب فيُرسل التغيير إلى الخادم
    store.setOrderStatus('ordr_abc123', OrderStatus.preparing);
    await tester.pump();
    final patch = requests.lastWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/api/sync/rkn-bsrh/orders/ordr_abc123');
    expect((jsonDecode(patch.body) as Map)['status'], 'preparing');

    // السحب التالي يرسل المؤشّر الذي أعطاه الخادم
    await tester.pump(const Duration(seconds: 5));
    expect(requests.lastWhere((r) => r.method == 'GET').url.queryParameters['since'], '7');

    // ٥. تغيير رابط المطعم ينقل نسخة الخادم: النشر بالرابط الجديد مع القديم
    store.updateRestaurant(restaurantId, (r) => r.slug = 'rkn-albasra');
    await tester.pump(const Duration(seconds: 2));
    final moved = requests.lastWhere((r) => r.method == 'PUT' && !r.url.path.contains('/images/'));
    expect(moved.url.path, '/api/sync/rkn-albasra');
    expect((jsonDecode(moved.body) as Map)['previous_slug'], 'rkn-bsrh');
    expect(store.db.syncKeys[restaurantId]?.slug, 'rkn-albasra');

    // ٦. حذف الحساب يُزيل المنيو المنشور بآخر رابط، ثم يُنسى المفتاح
    final profile = getSessionProfile(store.db)!;
    expect(store.deleteAccount(profile.id, _password).ok, isTrue);
    await tester.pump();
    final delete = requests.lastWhere((r) => r.method == 'DELETE');
    expect(delete.url.path, '/api/sync/rkn-albasra');
    expect(delete.headers['x-sync-key'], key);
    expect(store.db.syncKeys, isEmpty);

    sync.dispose();
  });

  testWidgets('بلا اتصال: يظهر الخطأ وتُعاد المحاولة بعد ٢٠ ثانية', (tester) async {
    final (:store, restaurantId: _) = _restaurant();
    var calls = 0;
    var online = false;
    final client = MockClient((request) async {
      calls++;
      if (!online) throw http.ClientException('offline');
      return http.Response(
        jsonEncode({'ok': true, 'missing': <String>[]}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final sync = SyncService(store, client: client, siteUrl: 'https://sufra.test')..start();

    await tester.pump(const Duration(seconds: 2));
    expect(sync.phase, PublishPhase.error);
    expect(sync.error, 'لا يوجد اتصال بالإنترنت');

    online = true;
    final before = calls;
    await tester.pump(const Duration(seconds: 21));
    expect(calls, greaterThan(before));
    expect(sync.phase, PublishPhase.saved);

    sync.dispose();
  });
}
