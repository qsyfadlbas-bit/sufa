// منيو العميل: يبقى حيث تركه العميل وهو يتصفّح للأسفل، ولا يعود للأعلى حين
// يتبدّل القسم النشط في الشريط المثبّت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sufra/app.dart';
import 'package:sufra/core/feedback.dart';
import 'package:sufra/data/cart.dart';
import 'package:sufra/data/models.dart';
import 'package:sufra/data/seed.dart';
import 'package:sufra/data/store.dart';
import 'package:sufra/state/prefs.dart';
import 'package:sufra/ui/storefront/storefront_menu.dart';
import 'package:sufra/ui/storefront/storefront_page.dart';

const _rid = 'rest_demo';

Future<void> _settle(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

/// منيو مطعم الاختبار مفتوحًا طوال اليوم، بعدد من الأقسام يفيض عن عرض الشاشة
Future<DataStore> _openMenu(WidgetTester tester, {int categories = 12}) async {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  final db = createSeedDB();
  for (final r in db.restaurants) {
    for (final h in r.workingHours) {
      h
        ..closed = false
        ..open = '00:00'
        ..close = '23:59';
    }
  }
  db.dishes.removeWhere((d) => d.restaurantId == _rid);
  db.categories.removeWhere((c) => c.restaurantId == _rid);
  for (var c = 0; c < categories; c++) {
    db.categories.add(Category(id: 'c$c', restaurantId: _rid, name: 'قسم $c', sortOrder: c, isVisible: true));
    for (var d = 0; d < 6; d++) {
      db.dishes.add(
        Dish(
          id: 'c$c-d$d',
          restaurantId: _rid,
          categoryId: 'c$c',
          name: 'طبق $c-$d',
          description: 'وصف قصير للطبق',
          price: 10 + d.toDouble(),
          compareAtPrice: null,
          imageUrl: null,
          isAvailable: true,
          isFeatured: false,
          allowNote: false,
          sortOrder: d,
        ),
      );
    }
  }
  final store = DataStore.memory(db);
  await tester.pumpWidget(SufraApp(store: store, prefs: AppPrefs(sp)..chimeEnabled = false, carts: CartRegistry(sp)));
  navigatorKey.currentState!.push(storefrontRoute(db.restaurants.firstWhere((r) => r.id == _rid).slug));
  await _settle(tester);
  return store;
}

ScrollPosition _menuPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(StorefrontMenu),
        matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down),
      ),
    )
    .position;

ScrollPosition _chipsPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(StorefrontMenu),
        matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.left),
      ),
    )
    .position;

Finder _chip(int c) => find.descendant(
  of: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.left),
  matching: find.text('قسم $c'),
);

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('التمرير للأسفل عبر الأقسام لا يُرجع العميل إلى الأعلى', (tester) async {
    await _openMenu(tester);
    final menu = _menuPosition(tester);
    expect(menu.maxScrollExtent, greaterThan(3000));

    // خطوات متتالية حتى آخر المنيو، وبعد كل خطوة تنتهي كل الحركات
    while (menu.extentAfter > 1) {
      final before = menu.pixels;
      await tester.dragFrom(const Offset(190, 560), const Offset(0, -350));
      final dragged = menu.pixels;
      expect(dragged, greaterThan(before), reason: 'السحب للأسفل يحرّك القائمة');
      await _settle(tester);
      expect(menu.pixels, closeTo(dragged, 1), reason: 'القائمة تبقى حيث تركها العميل عند $dragged');
    }
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('شريط الأقسام يتبع القسم النشط حتى لو كان خارج الشاشة', (tester) async {
    await _openMenu(tester);
    final menu = _menuPosition(tester);
    final chips = _chipsPosition(tester);
    expect(chips.maxScrollExtent, greaterThan(0), reason: 'الأقسام تفيض عن عرض الشاشة');
    expect(chips.pixels, 0);

    // قفزة مباشرة إلى آخر المنيو: آخر رمز أبعد من المبني مسبقًا في قائمة كسولة
    menu.jumpTo(menu.maxScrollExtent);
    await _settle(tester);

    expect(menu.pixels, menu.maxScrollExtent, reason: 'حركة الشريط لا تمسّ موضع المنيو');
    expect(chips.pixels, greaterThan(0), reason: 'الشريط تحرّك ليُظهر القسم النشط');
    final last = tester.getRect(_chip(11));
    expect(last.left, greaterThanOrEqualTo(0));
    expect(last.right, lessThanOrEqualTo(tester.view.physicalSize.width / tester.view.devicePixelRatio));
    await _dispose(tester);
  });

  testWidgets('الضغط على رمز قسم ينقل إليه، ولا يزيحه تحديث الشريط', (tester) async {
    await _openMenu(tester);
    final menu = _menuPosition(tester);

    await tester.tap(_chip(2));
    await _settle(tester);

    expect(menu.pixels, greaterThan(0));
    final at = menu.pixels;
    final heading = find.text('قسم 2').last;
    // عنوان القسم يقف تحت الشريط المثبّت مباشرة
    expect(tester.getRect(heading).top, lessThan(150));
    await _settle(tester);
    expect(menu.pixels, at);
    await _dispose(tester);
  });

  testWidgets('البحث بمسافات فقط لا يوقف تتبّع القسم النشط', (tester) async {
    await _openMenu(tester);
    final menu = _menuPosition(tester);
    final chips = _chipsPosition(tester);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    menu.jumpTo(menu.maxScrollExtent);
    await _settle(tester);

    expect(chips.pixels, greaterThan(0));
    await _dispose(tester);
  });
}
