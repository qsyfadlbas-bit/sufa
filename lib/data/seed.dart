import 'models.dart';
import 'utils.dart';

/// مطعم تجريبي عراقي كامل — أقسام وأطباق وخيارات وطاولات وطلبات سابقة،
/// بالدينار العراقي وأرقام موبايل عراقية وعناوين بغدادية.
/// نفس بيانات الموقع (src/lib/mock/seed.ts) حرفيًا، ليكون التطبيق قابلًا
/// للتجربة فورًا: التقارير ليست فارغة، وشاشة الطلبات فيها طلبات حقيقية،
/// والمنيو فيه عرض وطبق نافد.
///
/// أسماء الأطباق تتجنّب «گ» و«چ» لأن خط العناوين (Tajawal) لا يحتويهما.

const _rId = 'rest_demo';

const _min = 60000;
const _hour = 60 * _min;
const _day = 24 * _hour;

String _ago(int ms) => isoAt(DateTime.now().subtract(Duration(milliseconds: ms)));

const dbVersion = 1;

/// بيانات الدخول التجريبية — تُعرض في شاشة الدخول لتسهيل التجربة
class DemoAccount {
  const DemoAccount(this.phone, this.password, this.label);

  final String phone;
  final String password;
  final String label;
}

const demoAccounts = [
  DemoAccount('07701234567', '123456', 'صاحب المطعم'),
  DemoAccount('07809876543', '123456', 'كاشير'),
  DemoAccount('07500000000', 'admin123', 'مشرف المنصة'),
];

const demoSlug = 'al-rukn';

List<Plan> _plans() => [
  Plan(
    id: 'plan_free',
    name: 'مجانية',
    price: 0,
    maxDishes: 0,
    maxTables: 0,
    features: ['منيو غير محدود', 'طلبات غير محدودة', 'رمز QR', 'تقارير أساسية'],
    isActive: true,
  ),
  Plan(
    id: 'plan_basic',
    name: 'أساسية',
    price: 25000,
    maxDishes: 0,
    maxTables: 0,
    features: ['كل مزايا المجانية', 'إشعار واتساب', 'حسابات موظفين', 'تقارير متقدمة'],
    isActive: false,
  ),
  Plan(
    id: 'plan_pro',
    name: 'متقدمة',
    price: 50000,
    maxDishes: 0,
    maxTables: 0,
    features: ['كل مزايا الأساسية', 'دفع إلكتروني', 'فروع متعددة', 'دومين خاص'],
    isActive: false,
  ),
];

Restaurant _restaurant() => Restaurant(
  id: _rId,
  slug: demoSlug,
  name: 'الركن البغدادي',
  description: 'مشاوي وأكلات عراقية على أصولها — طازجة يوميًا',
  ownerName: 'أحمد عبد الكريم',
  phone: '07701234567',
  logoUrl: null,
  coverUrl: null,
  themeColor: '#0e6b4f',
  template: MenuTemplate.classic,
  currency: 'IQD',
  // الأسعار في المنيو نهائية كما هو المعتاد في العراق
  taxRate: 0,
  taxIncluded: true,
  workingHours: [
    for (final (i, h) in defaultWorkingHours().indexed)
      i == 5 ? WorkingHour(closed: h.closed, open: '13:00', close: '23:59') : h,
  ],
  dineInEnabled: true,
  pickupEnabled: true,
  deliveryEnabled: true,
  deliveryFee: 3000,
  minOrder: 5000,
  cashEnabled: true,
  cardEnabled: true,
  isActive: true,
  planId: 'plan_free',
  createdAt: _ago(40 * _day),
);

List<Profile> _profiles() => [
  Profile(
    id: 'prof_owner',
    name: 'أحمد عبد الكريم',
    phone: '07701234567',
    password: '123456',
    role: Role.owner,
    restaurantId: _rId,
    createdAt: _ago(40 * _day),
  ),
  Profile(
    id: 'prof_staff',
    name: 'مصطفى جاسم',
    phone: '07809876543',
    password: '123456',
    role: Role.staff,
    restaurantId: _rId,
    createdAt: _ago(12 * _day),
  ),
  Profile(
    id: 'prof_admin',
    name: 'مشرف المنصة',
    phone: '07500000000',
    password: 'admin123',
    role: Role.admin,
    restaurantId: null,
    createdAt: _ago(60 * _day),
  ),
];

List<Category> _categories() => [
  for (final (i, name) in const ['مقبلات', 'مشاوي', 'أطباق رئيسية', 'معجنات', 'حلويات', 'مشروبات'].indexed)
    Category(id: 'cat_${i + 1}', restaurantId: _rId, name: name, sortOrder: i, isVisible: true),
];

class _DishSeed {
  const _DishSeed(
    this.id,
    this.name,
    this.description,
    this.price, {
    this.compareAt,
    this.featured = false,
    this.allowNote = false,
    this.available = true,
  });

  final String id;
  final String name;
  final String description;
  final double price;
  final double? compareAt;
  final bool featured;
  final bool allowNote;
  final bool available;
}

const _dishSeeds = <String, List<_DishSeed>>{
  'cat_1': [
    _DishSeed('dish_1', 'حمص بالطحينة', 'حمص مطحون ناعم مع طحينة وزيت زيتون', 3000),
    _DishSeed('dish_2', 'متبل باذنجان', 'باذنجان مشوي على الفحم مع لبن وثوم', 3000),
    _DishSeed('dish_3', 'تبولة', 'برغل ناعم، معدنوس، طماطة، وعصير نومي حامض', 3500),
    _DishSeed('dish_4', 'فتوش', 'خضرة موسمية مع خبز محمّص ودبس رمان', 4000, compareAt: 5000),
    _DishSeed('dish_5', 'ورق عنب', 'ملفوف باليد ومحشي تمن وخضرة — ١٢ حبة', 5000),
    _DishSeed('dish_6', 'كبة حلب', 'كبة التمن العراقية محشية لحم وزبيب — ٤ حبات', 4000),
  ],
  'cat_2': [
    _DishSeed('dish_7', 'شيش طاووق', 'قطع دجاج متبّلة باللبن والنومي على الفحم', 8000, allowNote: true),
    _DishSeed('dish_8', 'كباب عراقي', 'لحم غنم مفروم طازج على الفحم مع بصل وسماق', 9000),
    _DishSeed('dish_9', 'ريش غنم', 'ريش غنم طرية مشوية على الفحم', 18000),
    _DishSeed(
      'dish_10',
      'مشاوي مشكّلة',
      'تكة، كباب، ريش، وشيش طاووق — مع التمن والصلصات',
      25000,
      featured: true,
      allowNote: true,
    ),
    _DishSeed('dish_11', 'تكة لحم', 'قطع لحم غنم متبّلة على الفحم', 10000),
  ],
  'cat_3': [
    _DishSeed('dish_12', 'شاورما دجاج صاج', 'شاورما دجاج، بطاطا، طرشي، وصوص ثوم', 4000, allowNote: true),
    _DishSeed('dish_13', 'شاورما لحم', 'لحم شاورما مع طحينة ومعدنوس وبصل', 5000, allowNote: true),
    _DishSeed('dish_14', 'تشريب دجاج', 'خبز عراقي منقوع بمرق الدجاج مع الحمص والنومي بصرة', 7000),
    _DishSeed('dish_15', 'تمن وفاصوليا', 'فاصوليا يابسة بمرق الطماطة مع تمن عنبر', 6000),
    _DishSeed('dish_16', 'قوزي على تمن', 'لحم غنم طري على تمن بالمكسرات والزبيب', 15000, featured: true),
    _DishSeed('dish_17', 'سمك مسكوف', 'سمك نهري مشوي على الحطب على الطريقة البغدادية', 30000, available: false),
  ],
  'cat_4': [
    _DishSeed('dish_18', 'منقوشة زعتر', 'زعتر وزيت زيتون على عجين طازج', 1500),
    _DishSeed('dish_19', 'منقوشة جبن', 'جبن عرب مع حبة سودة', 2500),
    _DishSeed('dish_20', 'فطائر سبانخ', 'ثلاث حبات بالسماق والبصل', 2000),
    _DishSeed('dish_21', 'لحم بعجين', 'لحم مفروم مع دبس رمان على الطريقة الموصلية', 2500),
  ],
  'cat_5': [
    _DishSeed('dish_22', 'كنافة بالجبن', 'كنافة ناعمة مع جبن وقطر — تُقدّم ساخنة', 4000, featured: true),
    _DishSeed('dish_23', 'بقلاوة', 'ست قطع مشكّلة بالفستق والجوز', 5000),
    _DishSeed('dish_24', 'كاهي وقيمر', 'كاهي هش مع قيمر عرب ودبس', 4000),
    _DishSeed('dish_25', 'كليجة', 'معمول عراقي بالتمر والهيل — ست حبات', 3000),
  ],
  'cat_6': [
    _DishSeed('dish_26', 'شاي عراقي', 'استكان شاي مهيّل', 500),
    _DishSeed('dish_27', 'قهوة عربية', 'قهوة مهيّلة مع تمر', 1500),
    _DishSeed('dish_28', 'عصير نومي بالنعناع', 'نومي حامض طازج يُعصر عند الطلب', 2000),
    _DishSeed('dish_29', 'شنينة', 'لبن مخفوق بارد', 1000),
    _DishSeed('dish_30', 'ماء معدني', '٥٠٠ مل', 500),
  ],
};

List<Dish> _dishes() => [
  for (final entry in _dishSeeds.entries)
    for (final (i, d) in entry.value.indexed)
      Dish(
        id: d.id,
        restaurantId: _rId,
        categoryId: entry.key,
        name: d.name,
        description: d.description,
        price: d.price,
        compareAtPrice: d.compareAt,
        imageUrl: null,
        isAvailable: d.available,
        isFeatured: d.featured,
        allowNote: d.allowNote,
        sortOrder: i,
      ),
];

class _GroupSeed {
  const _GroupSeed(this.id, this.dishId, this.name, this.type, this.required, this.min, this.max, this.options);

  final String id;
  final String dishId;
  final String name;
  final OptionGroupType type;
  final bool required;
  final int min;
  final int max;
  final List<(String, double, bool)> options;
}

const _single = OptionGroupType.single;
const _multi = OptionGroupType.multi;

const _groupSeeds = [
  _GroupSeed('grp_1', 'dish_12', 'الحجم', _single, true, 1, 1, [
    ('صغير', 0, true),
    ('وسط', 1000, false),
    ('كبير', 2000, false),
  ]),
  _GroupSeed('grp_2', 'dish_12', 'إضافات', _multi, false, 0, 0, [
    ('بطاطا زيادة', 1000, false),
    ('جبن', 750, false),
    ('صوص ثوم زيادة', 250, false),
    ('طرشي زيادة', 250, false),
  ]),
  _GroupSeed('grp_3', 'dish_13', 'الحجم', _single, true, 1, 1, [('صغير', 0, true), ('كبير', 2000, false)]),
  _GroupSeed('grp_4', 'dish_10', 'عدد الأشخاص', _single, true, 1, 1, [
    ('شخصان', 0, true),
    ('أربعة أشخاص', 22000, false),
  ]),
  _GroupSeed('grp_5', 'dish_10', 'الجانب', _single, true, 1, 1, [
    ('تمن', 0, true),
    ('خبز تنور', 0, false),
    ('بطاطا مقلية', 1500, false),
  ]),
  _GroupSeed('grp_6', 'dish_16', 'نوع اللحم', _single, true, 1, 1, [('لحم غنم', 0, true), ('لحم عجل', -2000, false)]),
  _GroupSeed('grp_7', 'dish_16', 'إضافات', _multi, false, 0, 2, [
    ('طرشي', 500, false),
    ('سلطة', 1500, false),
    ('لبن', 1000, false),
  ]),
  _GroupSeed('grp_8', 'dish_7', 'الكمية', _single, true, 1, 1, [('طلب كامل', 0, true), ('نصف طلب', -3500, false)]),
  _GroupSeed('grp_9', 'dish_18', 'إضافات', _multi, false, 0, 0, [('جبن', 1000, false), ('خضرة', 500, false)]),
  _GroupSeed('grp_10', 'dish_27', 'التحضير', _single, true, 1, 1, [('سادة', 0, true), ('هيل زيادة', 250, false)]),
];

List<RestaurantTable> _tables() => [
  for (var i = 0; i < 8; i++)
    RestaurantTable(
      id: 'tbl_${i + 1}',
      restaurantId: _rId,
      label: 'طاولة ${i + 1}',
      qrToken: 't${i + 1}x${(i + 1) * 7919}',
    ),
];

class _LineSeed {
  const _LineSeed(this.dishId, this.qty, {this.note = '', this.options = const []});

  final String dishId;
  final int qty;
  final String note;
  final List<(String, double)> options;
}

class _OrderSeed {
  const _OrderSeed({
    required this.id,
    required this.number,
    required this.type,
    this.table,
    required this.name,
    required this.phone,
    this.address = '',
    this.note = '',
    required this.status,
    this.pay = PaymentMethod.cash,
    this.paid = false,
    required this.msAgo,
    required this.lines,
  });

  final String id;
  final int number;
  final OrderType type;
  final String? table;
  final String name;
  final String phone;
  final String address;
  final String note;
  final OrderStatus status;

  /// طريقة الدفع التي اختارها العميل
  final PaymentMethod pay;

  /// هل أكّد الكاشير استلام المبلغ؟
  final bool paid;
  final int msAgo;
  final List<_LineSeed> lines;
}

const _orderSeeds = [
  _OrderSeed(
    id: 'ord_1',
    number: 1041,
    type: OrderType.dineIn,
    table: 'tbl_3',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.newOrder,
    msAgo: 3 * _min,
    lines: [
      _LineSeed('dish_12', 2, options: [('وسط', 1000), ('جبن', 750)], note: 'بدون طرشي'),
      _LineSeed('dish_29', 2),
    ],
  ),
  _OrderSeed(
    id: 'ord_2',
    number: 1040,
    type: OrderType.delivery,
    name: 'أم يوسف',
    phone: '07712345678',
    address: 'الكرادة داخل، محلة ٩٠٥، زقاق ١٢، دار ٤ — قرب ساحة كهرمانة',
    status: OrderStatus.newOrder,
    msAgo: 9 * _min,
    lines: [
      _LineSeed('dish_16', 1, options: [('لحم غنم', 0), ('طرشي', 500)]),
      _LineSeed('dish_1', 1),
      _LineSeed('dish_22', 2),
    ],
  ),
  _OrderSeed(
    id: 'ord_3',
    number: 1039,
    type: OrderType.pickup,
    name: 'علي',
    phone: '07801112233',
    status: OrderStatus.preparing,
    pay: PaymentMethod.card,
    msAgo: 22 * _min,
    note: 'أجي أستلمه بعد نص ساعة',
    lines: [
      _LineSeed('dish_10', 1, options: [('أربعة أشخاص', 22000), ('تمن', 0)]),
      _LineSeed('dish_4', 1),
    ],
  ),
  _OrderSeed(
    id: 'ord_4',
    number: 1038,
    type: OrderType.dineIn,
    table: 'tbl_6',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.ready,
    msAgo: 34 * _min,
    lines: [
      _LineSeed('dish_7', 1, options: [('طلب كامل', 0)]),
      _LineSeed('dish_3', 1),
      _LineSeed('dish_26', 1),
    ],
  ),
  _OrderSeed(
    id: 'ord_5',
    number: 1037,
    type: OrderType.dineIn,
    table: 'tbl_1',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.completed,
    pay: PaymentMethod.card,
    paid: true,
    msAgo: 2 * _hour,
    lines: [
      _LineSeed('dish_9', 2),
      _LineSeed('dish_5', 1),
      _LineSeed('dish_27', 2, options: [('هيل زيادة', 250)]),
    ],
  ),
  _OrderSeed(
    id: 'ord_6',
    number: 1036,
    type: OrderType.delivery,
    name: 'مهند جاسم',
    phone: '07901122334',
    address: 'المنصور، شارع ١٤ رمضان، قرب مول المنصور، عمارة ٣',
    status: OrderStatus.completed,
    paid: true,
    msAgo: 4 * _hour,
    lines: [
      _LineSeed('dish_12', 3, options: [('كبير', 2000)]),
      _LineSeed('dish_30', 3),
    ],
  ),
  _OrderSeed(
    id: 'ord_7',
    number: 1035,
    type: OrderType.pickup,
    name: 'نور',
    phone: '07705556677',
    status: OrderStatus.cancelled,
    msAgo: 5 * _hour,
    lines: [_LineSeed('dish_14', 1)],
  ),
  _OrderSeed(
    id: 'ord_8',
    number: 1030,
    type: OrderType.dineIn,
    table: 'tbl_4',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.completed,
    pay: PaymentMethod.card,
    paid: true,
    msAgo: 1 * _day + 3 * _hour,
    lines: [
      _LineSeed('dish_16', 2, options: [('لحم غنم', 0)]),
      _LineSeed('dish_1', 2),
      _LineSeed('dish_22', 1),
    ],
  ),
  _OrderSeed(
    id: 'ord_9',
    number: 1028,
    type: OrderType.delivery,
    name: 'أبو زياد',
    phone: '07502223344',
    address: 'زيونة، شارع الربيعي، عمارة ٧، الطابق الثاني',
    status: OrderStatus.completed,
    paid: true,
    msAgo: 1 * _day + 6 * _hour,
    lines: [
      _LineSeed('dish_10', 1, options: [('شخصان', 0), ('خبز تنور', 0)]),
      _LineSeed('dish_28', 2),
    ],
  ),
  _OrderSeed(
    id: 'ord_10',
    number: 1022,
    type: OrderType.pickup,
    name: 'سامر',
    phone: '07813334455',
    status: OrderStatus.completed,
    paid: true,
    msAgo: 2 * _day + 5 * _hour,
    lines: [
      _LineSeed('dish_12', 4, options: [('وسط', 1000)]),
      _LineSeed('dish_18', 4, options: [('جبن', 1000)]),
    ],
  ),
  _OrderSeed(
    id: 'ord_11',
    number: 1015,
    type: OrderType.dineIn,
    table: 'tbl_2',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.completed,
    pay: PaymentMethod.card,
    paid: true,
    msAgo: 3 * _day + 2 * _hour,
    lines: [_LineSeed('dish_8', 2), _LineSeed('dish_6', 1), _LineSeed('dish_23', 1)],
  ),
  _OrderSeed(
    id: 'ord_12',
    number: 1009,
    type: OrderType.delivery,
    name: 'رنا',
    phone: '07714445566',
    address: 'اليرموك، شارع الأطباء، دار ٢٢ — قرب الإشارة الضوئية',
    status: OrderStatus.completed,
    paid: true,
    msAgo: 4 * _day + 4 * _hour,
    lines: [_LineSeed('dish_15', 2), _LineSeed('dish_24', 2)],
  ),
  _OrderSeed(
    id: 'ord_13',
    number: 1002,
    type: OrderType.dineIn,
    table: 'tbl_7',
    name: 'زبون الطاولة',
    phone: '',
    status: OrderStatus.completed,
    paid: true,
    msAgo: 6 * _day + 3 * _hour,
    lines: [_LineSeed('dish_9', 1), _LineSeed('dish_11', 1), _LineSeed('dish_2', 1), _LineSeed('dish_26', 2)],
  ),
];

/// يُنشئ قاعدة البيانات التجريبية كاملة
DB createSeedDB() {
  final restaurant = _restaurant();
  final dishes = _dishes();
  final tables = _tables();

  final groups = <OptionGroup>[];
  final options = <DishOption>[];
  for (final (gi, g) in _groupSeeds.indexed) {
    groups.add(
      OptionGroup(
        id: g.id,
        dishId: g.dishId,
        name: g.name,
        type: g.type,
        isRequired: g.required,
        minSelect: g.min,
        maxSelect: g.max,
        sortOrder: gi,
      ),
    );
    for (final (oi, (name, delta, isDefault)) in g.options.indexed) {
      options.add(
        DishOption(
          id: '${g.id}_opt_${oi + 1}',
          groupId: g.id,
          name: name,
          priceDelta: delta,
          isDefault: isDefault,
          sortOrder: oi,
        ),
      );
    }
  }

  final orders = <Order>[];
  final items = <OrderItem>[];
  final itemOptions = <OrderItemOption>[];
  for (final seed in _orderSeeds) {
    var subtotal = 0.0;
    for (final (li, line) in seed.lines.indexed) {
      final dish = dishes.firstWhere((d) => d.id == line.dishId);
      final extras = line.options.fold(0.0, (s, o) => s + o.$2);
      final unit = round2(dish.price + extras);
      final lineTotal = round2(unit * line.qty);
      subtotal += lineTotal;

      final itemId = '${seed.id}_it_${li + 1}';
      items.add(
        OrderItem(
          id: itemId,
          orderId: seed.id,
          dishId: dish.id,
          dishName: dish.name,
          unitPrice: unit,
          qty: line.qty,
          note: line.note,
          lineTotal: lineTotal,
        ),
      );
      for (final (oi, (name, delta)) in line.options.indexed) {
        itemOptions.add(
          OrderItemOption(id: '${itemId}_op_${oi + 1}', orderItemId: itemId, optionName: name, priceDelta: delta),
        );
      }
    }

    final deliveryFee = seed.type == OrderType.delivery ? restaurant.deliveryFee : 0.0;
    final bill = computeBill(
      subtotal: round2(subtotal),
      taxRate: restaurant.taxRate,
      taxIncluded: restaurant.taxIncluded,
      deliveryFee: deliveryFee,
    );
    final created = _ago(seed.msAgo);
    orders.add(
      Order(
        id: seed.id,
        restaurantId: _rId,
        orderNumber: seed.number,
        type: seed.type,
        tableId: seed.table,
        tableLabel: seed.table == null ? null : tables.where((t) => t.id == seed.table).firstOrNull?.label,
        customerName: seed.name,
        customerPhone: seed.phone,
        address: seed.address,
        note: seed.note,
        status: seed.status,
        subtotal: bill.subtotal,
        taxAmount: bill.taxAmount,
        deliveryFee: bill.deliveryFee,
        total: bill.total,
        currency: restaurant.currency,
        paymentMethod: seed.pay,
        paymentStatus: seed.paid ? PaymentStatus.paid : PaymentStatus.unpaid,
        createdAt: created,
        updatedAt: created,
      ),
    );
  }

  return DB(
    version: dbVersion,
    restaurants: [restaurant],
    profiles: _profiles(),
    categories: _categories(),
    dishes: dishes,
    optionGroups: groups,
    options: options,
    tables: tables,
    orders: orders,
    orderItems: items,
    orderItemOptions: itemOptions,
    plans: _plans(),
    subscriptions: [
      Subscription(
        id: 'sub_demo',
        restaurantId: _rId,
        planId: 'plan_free',
        status: SubscriptionStatus.active,
        expiresAt: null,
      ),
    ],
    session: null,
    orderSeq: {_rId: 1041},
  );
}
