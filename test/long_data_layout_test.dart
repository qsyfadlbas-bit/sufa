// اختبار إجهاد التخطيط: بيانات بأطول ما يكتبه مطعم حقيقي، على أضيق جوال، وبخط
// الجوال المكبّر حتى الضعف. أي تجاوز للمساحة أو خطأ بناء في أي شاشة يُفشله، ويطبع
// كل الأخطاء معًا مع موضعها في الكود. وللمراجعة البصرية يحفظ لقطة لكل شاشة:
//   SHOT_DIR=/path/to/dir flutter test test/long_data_layout_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sufra/app.dart';
import 'package:sufra/core/feedback.dart';
import 'package:sufra/data/cart.dart';
import 'package:sufra/data/models.dart';
import 'package:sufra/data/mutations.dart';
import 'package:sufra/data/seed.dart';
import 'package:sufra/data/store.dart';
import 'package:sufra/state/nav.dart';
import 'package:sufra/state/prefs.dart';
import 'package:sufra/data/queries.dart';
import 'package:sufra/ui/menu/dish_editor_screen.dart';
import 'package:sufra/ui/orders/orders_tool.dart';
import 'package:sufra/ui/storefront/dish_sheet.dart';
import 'package:sufra/ui/storefront/order_status_screen.dart';
import 'package:sufra/ui/storefront/storefront_menu.dart';
import 'package:sufra/ui/storefront/storefront_page.dart';
import 'package:sufra/ui/storefront/cart_screen.dart';
import 'package:sufra/ui/storefront/checkout_screen.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  const dir = 'assets/fonts';
  await load('Tajawal', ['$dir/Tajawal-Medium.ttf', '$dir/Tajawal-Bold.ttf', '$dir/Tajawal-ExtraBold.ttf']);
  await load('PlexArabic', [
    '$dir/IBMPlexSansArabic-Regular.ttf',
    '$dir/IBMPlexSansArabic-Medium.ttf',
    '$dir/IBMPlexSansArabic-SemiBold.ttf',
    '$dir/IBMPlexSansArabic-Bold.ttf',
  ]);
}

const _longName = 'شاورما دجاج بالصاج مع البطاطا المقلية والثومية الحارة وصوص الطحينة';
const _longWords = 'كلمةطويلةجدابلامسافاتتمتدعلىعرضالشاشةكلهاوزيادةحتىتتجاوزهافعلاوبكثير';

/// يطيل كل نص تكتبه المطاعم، ويكبّر الأسعار إلى أقصى ما يُعقل
void _stretch(DB db) {
  for (final r in db.restaurants) {
    r
      ..name = 'مطعم $_longName'
      ..description = '$_longName $_longName'
      ..minOrder = 99999
      ..deliveryFee = 12345.5
      ..currency = 'IQD';
    for (final h in r.workingHours) {
      h
        ..closed = false
        ..open = '00:00'
        ..close = '23:59';
    }
  }
  for (final (i, c) in db.categories.indexed) {
    c.name = i.isEven ? 'قسم $i $_longName' : 'ق$i$_longWords';
  }
  for (final (i, d) in db.dishes.indexed) {
    d
      ..name = i.isEven ? '$_longName $i' : '$_longWords$i'
      ..description = '$_longName $_longName'
      ..price = 1234567.5
      ..compareAtPrice = 2345678.5
      ..isFeatured = true
      ..allowNote = true;
  }
  for (final g in db.optionGroups) {
    g.name = 'مجموعة $_longName';
  }
  for (final o in db.options) {
    o
      ..name = 'خيار $_longName'
      ..priceDelta = 54321.5;
  }
  for (final t in db.tables) {
    t.label = 'طاولة $_longName';
  }
  for (final p in db.profiles) {
    p.name = 'موظف $_longName';
  }
  for (final o in db.orders) {
    o
      ..customerName = 'عميل $_longName'
      ..customerPhone = '+96477012345678901234'
      ..address = '$_longName $_longName'
      ..tableLabel = o.tableLabel == null ? null : 'طاولة $_longName'
      ..note = '$_longName $_longName'
      ..total = 98765432.5
      ..subtotal = 98765432.5;
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  for (final (size, scale) in const [(Size(320, 568), 1.0), (Size(320, 568), 2.0), (Size(393, 852), 2.0)]) {
    testWidgets('بيانات طويلة على شاشة ${size.width.toInt()} وخط ×$scale', (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      // نجمع كل الأخطاء بدل التوقف عند أولها، ومعها الشاشة التي ظهرت فيها
      var screen = '';
      final errors = <String>{};
      final original = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.toString();
        final where =
            RegExp(r'lib[/\\]ui[/\\][^\s:]+\.dart:\d+').allMatches(text).map((m) => m.group(0)).firstOrNull ?? '?';
        final what = details.exceptionAsString().split('\n').first;
        errors.add('[$screen] $where — $what');
      };

      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final db = createSeedDB();
      _stretch(db);
      final store = DataStore.memory(db);
      final carts = CartRegistry(sp);
      final prefs = AppPrefs(sp)..chimeEnabled = false;
      final shots = Platform.environment['SHOT_DIR'];
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: SufraApp(store: store, prefs: prefs, carts: carts),
        ),
      );
      await _settle(tester);

      Future<void> visit(String name) async {
        screen = name;
        await _settle(tester);
        if (shots == null) return;
        await tester.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await render.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/${size.width.toInt()}x$scale-$name.png').writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      NavState nav() =>
          Provider.of<NavState>(tester.element(find.byType(RootGate, skipOffstage: false)), listen: false);

      /// يمرّر أول قائمة عمودية لآخرها: ما تحت الشاشة في القوائم الكسولة لا يُبنى
      Future<void> scrollAll() async {
        final scrollables = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical);
        if (scrollables.evaluate().isEmpty) return;
        final state = tester.state<ScrollableState>(scrollables.last);
        for (var i = 0; i < 12 && state.position.extentAfter > 0; i++) {
          state.position.jumpTo((state.position.pixels + 500).clamp(0, state.position.maxScrollExtent));
          await tester.pump(const Duration(milliseconds: 40));
        }
      }

      // ==== صاحب المطعم: كل الأدوات ====
      await visit('login');
      store.signIn('07701234567', '123456');
      await visit('hub');
      await scrollAll();
      for (final tool in [
        ToolId.orders,
        ToolId.overview,
        ToolId.storefront,
        ToolId.menu,
        ToolId.printMenu,
        ToolId.tables,
        ToolId.reports,
        ToolId.staff,
        ToolId.settings,
      ]) {
        nav().open(tool);
        await visit(tool.name);
        await scrollAll();
      }

      // ==== قوالب المنيو الثلاثة كما يراها العميل ====
      final slug = db.restaurants.firstWhere((r) => r.id == 'rest_demo').slug;
      nav().goHome();
      await _settle(tester);
      final navigator = navigatorKey.currentState!;
      for (final template in MenuTemplate.values) {
        store.updateRestaurant('rest_demo', (r) => r.template = template);
        navigator.push(storefrontRoute(slug));
        await visit('storefront-${template.name}');
        await scrollAll();
        await visit('storefront-${template.name}-end');
        navigator.pop();
        await _settle(tester);
      }

      // ==== لوح الطبق، السلة، إتمام الطلب، المتابعة ====
      store.updateRestaurant('rest_demo', (r) => r.template = MenuTemplate.classic);
      final table = db.tables.firstWhere((t) => t.restaurantId == 'rest_demo');
      navigator.push(storefrontRoute(slug, tableToken: table.qrToken));
      await visit('storefront-table');
      final dishes = db.dishes.where((d) => d.restaurantId == 'rest_demo' && d.isAvailable).toList();
      final restaurant = db.restaurants.firstWhere((r) => r.id == 'rest_demo');
      for (final d in dishes.where((d) => db.optionGroups.any((g) => g.dishId == d.id)).take(4)) {
        showDishSheet(navigatorKey.currentContext!, dish: getDishWithOptions(store.db, d.id)!, restaurant: restaurant);
        await visit('dish-sheet');
        await scrollAll();
        navigator.pop();
        await _settle(tester);
      }
      final cart = carts.of(slug);
      for (final d in dishes.take(4)) {
        cart.add(d.id, const [], 'ملاحظة $_longName', 50);
      }
      await visit('storefront-cart-bar');
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => CartScreen(slug: slug, mode: StorefrontMode.guest),
        ),
      );
      await visit('cart');
      await scrollAll();
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => CheckoutScreen(slug: slug, mode: StorefrontMode.guest),
        ),
      );
      await visit('checkout');
      await scrollAll();
      navigator.pop();
      navigator.pop();
      navigator.pop();
      await _settle(tester);
      for (final o in db.orders.where((o) => o.restaurantId == 'rest_demo').take(4)) {
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => OrderStatusScreen(slug: slug, orderId: o.id, mode: StorefrontMode.guest),
          ),
        );
        await visit('order-status-${o.status.name}');
        await scrollAll();
        navigator.pop();
        await _settle(tester);
      }

      // ==== تفاصيل الطلب ومحرّر الطبق لصاحب المطعم ====
      for (final o in db.orders.where((o) => o.restaurantId == 'rest_demo').take(4)) {
        showOrderDetail(navigatorKey.currentContext!, o.id);
        await visit('order-detail-${o.status.name}');
        await scrollAll();
        navigator.pop();
        await _settle(tester);
      }
      navigator.push(MaterialPageRoute<void>(builder: (_) => DishEditorScreen(dishId: dishes.first.id)));
      await visit('dish-editor');
      await scrollAll();
      navigator.pop();
      await _settle(tester);

      // ==== مشرف المنصة ====
      store.signOut();
      await _settle(tester);
      store.signIn('07500000000', 'admin123');
      await visit('hub-admin');
      nav().open(ToolId.restaurants);
      await visit('admin-restaurants');
      await scrollAll();
      nav().open(ToolId.plans);
      await visit('admin-plans');
      await scrollAll();

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      FlutterError.onError = original;

      expect(errors, isEmpty, reason: '\n${errors.join('\n')}\n');
    });
  }
}
