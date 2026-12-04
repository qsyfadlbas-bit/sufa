import 'models.dart';

/// النسخة المنشورة من المطعم ودمج طلبات الخادم — المقابل لـ
/// src/lib/sync/snapshot.ts في الموقع، بالشكل نفسه حرفًا بحرف.
///
/// المطعم يبقى محفوظًا على هذا الجهاز، وتُنشر نسخة من منيوه إلى الموقع بعد
/// كل تعديل، فيفتح رمز QR المنيو على أي جوال. الطلبات التي يرسلها الزبائن
/// من جوالاتهم تُحفظ على الخادم، ويسحبها هذا الجهاز إلى شاشة الطلبات.
///
/// دوال صافية بلا شبكة: الشبكة والمؤقتات في state/sync_service.dart.

const snapshotVersion = 1;

/// طلبات الخادم تبدأ بهذه البادئة، فيعرفها الجهاز ويرسل تغيّر حالتها
const remoteOrderPrefix = 'ordr_';

/// المطعم التجريبي موجود في كل جهاز أصلًا: لا يُنشر
const demoRestaurantId = 'rest_demo';

/// الصورة في النسخة المنشورة مرجع `img:` تليه بصمة sha256 لنصّ data URL، وتُرفع نفسها
/// منفصلة مرة واحدة — حتى لا يحمّل كل زبون ميغابايتات الصور مع المنيو.
const imageRefPrefix = 'img:';

final _slugPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// روابط لا تُنشر: رابط المطعم التجريبي، ومسارات في الموقع نفسه
const _reservedSlugs = {'al-rukn', 'admin', 'api', 'dashboard', 'login', 'signup', 'm'};

bool isPublishableSlug(String slug) =>
    slug.length >= 2 && slug.length <= 60 && _slugPattern.hasMatch(slug) && !_reservedSlugs.contains(slug);

/// النسخة المنشورة JSON: كل ما يحتاجه جوال الزبون ليعرض المنيو ويطلب، ولا
/// شيء غيره — لا حسابات ولا كلمات مرور ولا طلبات ولا اسم المالك.
/// null للمطعم التجريبي أو المفقود.
Map<String, Object?>? buildSnapshot(DB db, String restaurantId) {
  if (restaurantId == demoRestaurantId) return null;
  Restaurant? restaurant;
  for (final r in db.restaurants) {
    if (r.id == restaurantId) restaurant = r;
  }
  if (restaurant == null) return null;
  final dishes = [
    for (final d in db.dishes)
      if (d.restaurantId == restaurantId) d,
  ];
  final dishIds = {for (final d in dishes) d.id};
  final groups = [
    for (final g in db.optionGroups)
      if (dishIds.contains(g.dishId)) g,
  ];
  final groupIds = {for (final g in groups) g.id};
  return {
    'version': snapshotVersion,
    'restaurant': {...restaurant.toJson(), 'owner_name': ''},
    'categories': [
      for (final c in db.categories)
        if (c.restaurantId == restaurantId) c.toJson(),
    ],
    'dishes': [for (final d in dishes) d.toJson()],
    'option_groups': [for (final g in groups) g.toJson()],
    'options': [
      for (final o in db.options)
        if (groupIds.contains(o.groupId)) o.toJson(),
    ],
    'tables': [
      for (final t in db.tables)
        if (t.restaurantId == restaurantId) t.toJson(),
    ],
    // آخر رقم طلب هنا — منه يكمل عدّاد الخادم فلا تتكرّر الأرقام
    'seq': db.orderSeq[restaurantId] ?? 1000,
  };
}

/// يستبدل صور data URL في النسخة بمراجعها، ويُرجع الصور مفهرسة بالبصمة
/// ليُرفع منها ما يقول الخادم إنه ينقصه فقط.
({Map<String, Object?> snapshot, Map<String, String> images}) extractImages(
  Map<String, Object?> snapshot,
  String Function(String dataUrl) hashOf,
) {
  final images = <String, String>{};
  Object? convert(Object? value) {
    if (value is! String || !value.startsWith('data:')) return value;
    final hash = hashOf(value);
    images[hash] = value;
    return '$imageRefPrefix$hash';
  }

  final restaurant = Map<String, Object?>.of(snapshot['restaurant']! as Map<String, Object?>);
  restaurant['logo_url'] = convert(restaurant['logo_url']);
  restaurant['cover_url'] = convert(restaurant['cover_url']);
  final dishes = [
    for (final dish in snapshot['dishes']! as List<Object?>)
      if (dish is Map<String, Object?>) {...dish, 'image_url': convert(dish['image_url'])},
  ];
  return (snapshot: {...snapshot, 'restaurant': restaurant, 'dishes': dishes}, images: images);
}

List<Map<String, Object?>> _maps(Object? value) => value is List
    ? [
        for (final v in value)
          if (v is Map<String, Object?>) v,
      ]
    : const [];

/// يدمج طلبات وصلت من الخادم: يستبدل الطلب إن وُجد ويضيفه إن لم يوجد، ويرفع
/// عدّاد الأرقام حتى لا يعطي الجهاز رقمًا استعمله الخادم. طلبات مطعم آخر
/// تُتجاهل.
void mergeRemoteOrders(DB draft, String restaurantId, List<Map<String, Object?>> orders) {
  final incoming = [
    for (final o in orders)
      if (o['restaurant_id'] == restaurantId && o['id'] is String) o,
  ];
  if (incoming.isEmpty) return;
  final ids = {for (final o in incoming) o['id']! as String};
  final oldItems = {
    for (final i in draft.orderItems)
      if (ids.contains(i.orderId)) i.id,
  };
  draft.orderItemOptions.removeWhere((o) => oldItems.contains(o.orderItemId));
  draft.orderItems.removeWhere((i) => ids.contains(i.orderId));
  draft.orders.removeWhere((o) => ids.contains(o.id));
  for (final json in incoming) {
    final order = Order.fromJson(json);
    draft.orders.add(order);
    for (final item in _maps(json['items'])) {
      draft.orderItems.add(OrderItem.fromJson(item));
      draft.orderItemOptions.addAll(_maps(item['options']).map(OrderItemOption.fromJson));
    }
    final current = draft.orderSeq[restaurantId] ?? 1000;
    if (order.orderNumber > current) draft.orderSeq[restaurantId] = order.orderNumber;
  }
}

/// حالة الطلب كما يعرفها الطرفان — الفرق بينها وبين المحلي تعديل يُرسَل
String orderStamp(OrderStatus status, PaymentStatus payment) => '${status.wire}|${payment.wire}';
