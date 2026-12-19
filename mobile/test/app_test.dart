import 'dart:async';
import 'dart:convert';

import 'package:branchops/core/api.dart';
import 'package:branchops/core/push.dart';
import 'package:branchops/core/widgets.dart';
import 'package:branchops/main.dart';
import 'package:branchops/core/period.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.tokens]);
  Tokens? tokens;

  @override
  Future<Tokens?> read() async => tokens;

  @override
  Future<void> write(Tokens? value) async => tokens = value;
}

http.Response json(Object? body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> membership(String role, String status) => {
  'branchId': 'b1',
  'organizationName': 'Deneme Kafe',
  'branchName': 'Antares',
  'role': role,
  'status': status,
};

Map<String, dynamic> product(String id, String name, String category, [String? supplierId]) => {
  'id': id,
  'name': name,
  'category': category,
  'unit': 'Liter',
  'defaultSupplierId': supplierId,
  'isActive': true,
};

class FakePush implements PushService {
  final _ids = StreamController<String>.broadcast();
  final _messages = StreamController<String>.broadcast();
  var registrations = 0;

  @override
  Stream<String> get ids => _ids.stream;
  @override
  Stream<String> get messages => _messages.stream;
  @override
  Future<void> register() async {
    registrations++;
    _ids.add('fid1');
  }

  void receive(String text) => _messages.add(text);
}

void main() {
  PushService? push;

  /// Answers "METHOD /path" from [routes]; records every request.
  late List<http.Request> requests;
  late Map<String, http.Response Function(http.Request)> routes;
  late MemoryTokenStore store;

  MockClient client() => MockClient((request) async {
    requests.add(request);
    return routes['${request.method} ${request.url.path}']?.call(request) ?? json({'code': 'unexpected'}, 500);
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          tokenStoreProvider.overrideWithValue(store),
          httpClientProvider.overrideWithValue(client()),
          pushServiceProvider.overrideWithValue(push),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    push = null;
    requests = [];
    routes = {};
    store = MemoryTokenStore(const Tokens('access', 'refresh'));
  });

  testWidgets('login shows server errors, then opens the branch', (tester) async {
    store = MemoryTokenStore();
    var accept = false;
    routes['POST /auth/login'] = (_) =>
        accept ? json({'accessToken': 'a', 'refreshToken': 'r'}) : json({'code': 'invalid_credentials'}, 401);
    routes['GET /memberships'] = (_) => json([membership('Owner', 'Active')]);
    await start(tester);

    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Geçerli bir e-posta yaz'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.enterText(find.byType(TextFormField).first, 'kaan@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);

    accept = true;
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Deneme Kafe  Antares', findRichText: true), findsOneWidget);
    expect(find.text('Tedarikçiler'), findsOneWidget);
    expect(store.tokens?.refresh, 'r');
  });

  testWidgets('pending user only sees the waiting screen until approved', (tester) async {
    var status = 'Pending';
    routes['GET /memberships'] = (_) => json([membership('Staff', status)]);
    await start(tester);
    expect(find.text('Onay bekleniyor'), findsOneWidget);

    await tester.tap(find.text('Durumu kontrol et'));
    await tester.pumpAndSettle();
    expect(find.text('İsteğin hâlâ onay bekliyor.'), findsOneWidget);

    status = 'Active';
    await tester.tap(find.text('Durumu kontrol et'));
    await tester.pumpAndSettle();
    expect(find.text('Deneme Kafe  Antares', findRichText: true), findsOneWidget);
    expect(find.text('Ürünler'), findsNothing); // Staff do not manage the catalog.
  });

  testWidgets('new user joins a branch from the onboarding screen', (tester) async {
    var joined = false;
    routes['GET /memberships'] = (_) => json([if (joined) membership('Manager', 'Pending')]);
    routes['POST /memberships/join'] = (_) {
      joined = true;
      return json(membership('Manager', 'Pending'));
    };
    await start(tester);

    await tester.tap(find.text('Şubeye katıl'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'ABCD2345');
    await tester.tap(find.text('Müdür'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Katılma isteği gönder'));
    await tester.pumpAndSettle();

    expect(find.text('Onay bekleniyor'), findsOneWidget); // The join form was closed as well.
    final body = requests.singleWhere((r) => r.url.path == '/memberships/join').body;
    expect(jsonDecode(body), {'joinCode': 'ABCD2345', 'role': 'Manager'});
  });

  testWidgets('a removed member is sent out of the open screen', (tester) async {
    var removed = false;
    routes['GET /memberships'] = (_) => json([if (!removed) membership('Manager', 'Active')]);
    routes['GET /suppliers'] = (_) => json({'code': 'no_branch_access'}, 403);
    await start(tester);

    removed = true;
    await tester.ensureVisible(find.text('Tedarikçiler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tedarikçiler'));
    await tester.pumpAndSettle();

    expect(find.text('Hoş geldin'), findsOneWidget);
  });

  testWidgets('a new supplier can be created while assigning it to a whole category', (tester) async {
    final suppliers = <Map<String, dynamic>>[];
    String? assigned;
    routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
    routes['GET /suppliers'] = (_) => json(suppliers);
    routes['GET /products'] = (_) => json([
      product('p1', 'Süt', 'İçecek', assigned),
      product('p2', 'Soda', 'İçecek', assigned),
      product('p3', 'Peçete', 'Sarf'),
    ]);
    routes['POST /suppliers'] = (_) {
      suppliers.add({'id': 's1', 'name': 'Sütçü', 'type': 'External', 'whatsAppPhone': null});
      return json(suppliers.single);
    };
    routes['POST /products/assign-supplier'] = (_) {
      assigned = 's1';
      return http.Response('', 204);
    };
    await start(tester);
    await tester.ensureVisible(find.text('Ürünler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ürünler'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tümünü seç').first);
    await tester.pumpAndSettle();
    // The button must stay above the keyboard, which is open after a search.
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pumpAndSettle();
    final keyboardTop = (tester.view.physicalSize.height - 600) / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(find.text('Tedarikçi ata')).dy, lessThan(keyboardTop));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tedarikçi ata'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeni tedarikçi ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Sütçü');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final body = requests.singleWhere((r) => r.url.path == '/products/assign-supplier').body;
    expect(jsonDecode(body), {
      'productIds': ['p1', 'p2'],
      'supplierId': 's1',
    });
    expect(requests.last.headers['X-Branch-Id'], 'b1');
    expect(find.text('L · Sütçü'), findsNWidgets(2));
    expect(find.text('L · Tedarikçi yok'), findsOneWidget);
  });

  testWidgets('products are filtered by category, and a search covers all of them', (tester) async {
    routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
    routes['GET /suppliers'] = (_) => json([]);
    routes['GET /products'] = (_) => json([product('p1', 'Süt', 'İçecek'), product('p2', 'Peçete', 'Sarf')]);
    await start(tester);
    await tester.ensureVisible(find.text('Ürünler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ürünler'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Sarf'));
    await tester.pumpAndSettle();
    expect(find.text('Peçete'), findsOneWidget);
    expect(find.text('Süt'), findsNothing);

    await tester.enterText(find.byType(TextField), 'sut');
    await tester.pumpAndSettle();
    expect(find.text('Süt'), findsOneWidget);
  });

  testWidgets('manager marks who worked, and each day is separate', (tester) async {
    final worked = <String>{};
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    final days = [day(DateTime.now()), day(DateUtils.addDaysToDate(DateTime.now(), -1))];
    routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
    for (final date in days) {
      routes['GET /attendance/$date'] = (_) => json([
        {
          'membershipId': 'm1',
          'fullName': 'Ali Barista',
          'role': 'Staff',
          'employmentType': 'PartTime',
          'worked': worked.contains(date),
        },
      ]);
      routes['PUT /attendance/$date/m1'] = (_) {
        worked.add(date);
        return http.Response('', 204);
      };
      routes['DELETE /attendance/$date/m1'] = (_) {
        worked.remove(date);
        return http.Response('', 204);
      };
    }
    await start(tester);
    await tester.tap(find.text('Kim çalıştı?'));
    await tester.pumpAndSettle();
    expect(find.text('Personel · Part-time'), findsOneWidget);

    await tester.tap(find.text('Ali Barista'));
    await tester.pumpAndSettle();
    expect(find.text('1 kişi çalıştı'), findsOneWidget);

    await tester.tap(find.byTooltip('Önceki'));
    await tester.pumpAndSettle();
    expect(find.text('1 kişi çalıştı'), findsNothing);

    await tester.tap(find.byTooltip('Sonraki'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ali Barista'));
    await tester.pumpAndSettle();
    expect(worked, isEmpty);
  });

  testWidgets('a week and a month show the days each person worked', (tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    Map<String, dynamic> person(Map<String, dynamic> extra) => {
      'membershipId': 'm1',
      'fullName': 'Ali Barista',
      'role': 'Staff',
      'employmentType': 'PartTime',
      ...extra,
    };
    routes['GET /memberships'] = (_) => json([membership('Owner', 'Active')]);
    routes['GET /attendance/${day(today)}'] = (_) => json([
      person({'worked': true}),
    ]);
    routes['GET /attendance'] = (_) => json([
      person({
        'days': [day(today)],
      }),
    ]);
    await start(tester);
    await tester.tap(find.text('Kim çalıştı?'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Haftalık'));
    await tester.pumpAndSettle();
    final monday = DateUtils.addDaysToDate(today, 1 - today.weekday);
    expect(requests.last.url.queryParameters, {'from': day(monday), 'to': day(DateUtils.addDaysToDate(monday, 6))});
    expect(find.text('1 gün'), findsOneWidget);
    expect(find.text('Pzt'), findsOneWidget);

    await tester.tap(find.text('Aylık'));
    await tester.pumpAndSettle();
    expect(requests.last.url.queryParameters, {
      'from': day(DateTime(today.year, today.month)),
      'to': day(DateTime(today.year, today.month + 1, 0)),
    });
    expect(find.text('Pzt'), findsNothing); // Opens per person.
    await tester.tap(find.text('Ali Barista'));
    await tester.pumpAndSettle();
    expect(find.text('28'), findsOneWidget);

    await tester.ensureVisible(find.text('${today.day}'));
    await tester.tap(find.text('${today.day}'));
    await tester.pumpAndSettle();
    expect(find.text('1 kişi çalıştı'), findsOneWidget); // Back to the day view.
  });

  group('waste', () {
    late List<Map<String, dynamic>> entries;

    Map<String, dynamic> entry(String id, String name, String category, String unit, double quantity, String reason) =>
        {
          'id': id,
          'productId': 'p$name',
          'productName': name,
          'category': category,
          'unit': unit,
          'quantity': quantity,
          'reason': reason,
          'note': id == 'w1' ? 'Dolapta kalmış' : null,
          'recordedBy': 'Ali Barista',
          'recordedAt': '2026-01-05T09:30:00Z',
        };

    setUp(() {
      entries = [
        entry('w1', 'Süt', 'İçecek', 'Liter', 0.1, 'Expired'),
        entry('w2', 'Süt', 'İçecek', 'Liter', 0.2, 'Broken'),
        entry('w3', 'Kruvasan', 'Yiyecek', 'Piece', 4, 'Unsold'),
      ];
      routes['GET /waste'] = (_) => json(entries);
    });

    Future<void> openScreen(WidgetTester tester, String role) async {
      // As tall as a phone; the default test screen is wide and low.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      routes['GET /memberships'] = (_) => json([membership(role, 'Active')]);
      await start(tester);
      await tester.ensureVisible(find.text('Zayi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zayi'));
      await tester.pumpAndSettle();
    }

    testWidgets('is added up per day, week and month', (tester) async {
      await openScreen(tester, 'Owner');
      expect(find.text('4 adet · 0,3 L'), findsOneWidget);
      expect(find.text('0,3 L'), findsOneWidget);
      expect(find.text('Zayi ekle'), findsNothing); // Owners only read.

      String day(DateTime d) => d.toIso8601String().substring(0, 10);
      final today = DateUtils.dateOnly(DateTime.now());
      for (final span in [Span.week, Span.month]) {
        await tester.tap(find.text(span.label));
        await tester.pumpAndSettle();
        final period = span.periodOf(today);
        expect(requests.last.url.queryParameters, {'from': day(period.first), 'to': day(period.last)});
      }
    });

    testWidgets('adds up each unit of a product separately', (tester) async {
      entries = [
        for (final unit in ['Pack', 'Piece', 'Case', 'Pack']) entry(unit, 'Bardak', 'Sarf', unit, 2, 'Broken'),
      ];
      await openScreen(tester, 'Owner');
      expect(find.text('2 adet · 4 paket · 2 koli'), findsNWidgets(2)); // The total and the product.
    });

    testWidgets('is searched and filtered by category and reason', (tester) async {
      await openScreen(tester, 'Owner');

      await tester.enterText(find.byType(TextField), 'sut');
      await tester.pumpAndSettle();
      expect(find.text('Kruvasan'), findsNothing);
      expect(find.text('Toplam zayi · 2 kayıt'), findsOneWidget);

      await tester.ensureVisible(find.text('Döküldü / kırıldı'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Döküldü / kırıldı'));
      await tester.pumpAndSettle();
      expect(find.text('0,2 L'), findsNWidgets(2)); // The total and the product.

      await tester.tap(find.widgetWithText(ChoiceChip, 'Yiyecek'));
      await tester.pumpAndSettle();
      expect(find.text('Aramana uyan kayıt yok.'), findsOneWidget);
    });

    testWidgets('can be deleted by the manager after a confirmation', (tester) async {
      routes['DELETE /waste/w1'] = (_) {
        entries.removeAt(0);
        return http.Response('', 204);
      };
      await openScreen(tester, 'Manager');
      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not: Dolapta kalmış'), findsOneWidget);

      await tester.tap(find.byTooltip('Sil').first);
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Sil'));
      await tester.pumpAndSettle();

      expect(find.text('Kayıt silindi.'), findsOneWidget);
      expect(find.textContaining('Dolapta kalmış'), findsNothing);
    });

    testWidgets('is recorded by staff with an amount and a reason', (tester) async {
      routes['GET /memberships'] = (_) => json([membership('Staff', 'Active')]);
      routes['GET /shortages'] = (_) => json([]);
      routes['GET /shortages/frequent'] = (_) => json([]);
      routes['GET /products'] = (_) => json([
        product('p1', 'Süt', 'İçecek'),
        product('p2', 'Peçete', 'Sarf'),
        {...product('p3', 'Eski ürün', 'Sarf'), 'isActive': false},
      ]);
      routes['POST /waste'] = (_) => http.Response('', 204);
      await start(tester);
      await tester.tap(find.text('Zayi ekle'));
      await tester.pumpAndSettle();
      expect(find.text('Eski ürün'), findsNothing);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Artır'));
      await tester.ensureVisible(find.text('Kaydet'));
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Nedenini seç.'), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.tap(find.text('koli'));
      await tester.tap(find.text('Tarihi geçti'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kaydet'));
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      expect(jsonDecode(requests.singleWhere((r) => r.method == 'POST').body), {
        'productId': 'p1',
        'quantity': 2.0,
        'unit': 'Case',
        'reason': 'Expired',
        'note': '',
      });
      expect(find.text('Zayi kaydedildi: Süt, 2 koli'), findsOneWidget);
    });
  });

  testWidgets('screens end above the system navigation bar', (tester) async {
    tester.view.padding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);
    routes['GET /memberships'] = (_) => json([membership('Owner', 'Active')]);
    await start(tester);
    expect(find.text('Deneme Kafe  Antares', findRichText: true), findsOneWidget);
    expect(tester.getBottomLeft(find.byType(Scaffold)).dy, 600 - 48);
  });

  testWidgets('weeks and months are whole calendar periods', (tester) async {
    final week = Span.week.periodOf(DateTime(2026, 12, 31));
    expect((week.first, week.last), (DateTime(2026, 12, 28), DateTime(2027, 1, 3)));
    final month = Span.month.periodOf(DateTime(2028, 2, 10));
    expect((month.first, month.last), (DateTime(2028, 2), DateTime(2028, 2, 29)));
  });

  testWidgets('orders are copied, marked as ordered and received', (tester) async {
    var status = 'Approved';
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
    routes['GET /shortages'] = (_) => json([
      if (status != 'Received')
        {
          'id': 'r1',
          'productId': 'p1',
          'productName': 'Süt',
          'unit': 'Liter',
          'requestedQty': 1,
          'approvedQty': 2.5,
          'level': 'Out',
          'status': status,
          'reportedBy': 'Ali Barista',
          'reportedAt': '2026-01-05T09:30:00Z',
          'orderedAt': status == 'Ordered' ? '2026-01-05T10:30:00Z' : null,
        },
    ]);
    routes['GET /shortages/order-list'] = (_) => json([
      if (status == 'Approved')
        {
          'supplierId': 's1',
          'supplierName': 'Sütçü',
          'supplierType': 'External',
          'whatsAppPhone': null,
          'items': [
            {'reportId': 'r1', 'productName': 'Süt', 'unit': 'Liter', 'quantity': 2.5, 'level': 'Out'},
          ],
        },
    ]);
    routes['POST /shortages/mark-ordered'] = (_) {
      status = 'Ordered';
      return json({'count': 1});
    };
    routes['POST /shortages/r1/receive'] = (_) {
      status = 'Received';
      return http.Response('', 204);
    };
    await start(tester);
    expect(find.text('1 ürün verilecek'), findsOneWidget);
    await tester.tap(find.text('Siparişler'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kopyala'));
    await tester.pumpAndSettle();
    expect(copied, 'Merhaba, Antares siparişi:\n- Süt: 2,5 L');

    await tester.tap(find.text('Sipariş verildi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evet, verildi'));
    await tester.pumpAndSettle();
    expect(jsonDecode(requests.singleWhere((r) => r.method == 'POST').body), {
      'ids': ['r1'],
    });
    expect(find.textContaining('Verilecek sipariş yok'), findsOneWidget);

    await tester.tap(find.text('Yolda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teslim alındı'));
    await tester.pumpAndSettle();
    expect(find.text('Teslim beklenen ürün yok.'), findsOneWidget);
  });

  group('notifications', () {
    late FakePush fake;
    var reports = 0;

    setUp(() {
      push = fake = FakePush();
      reports = 0;
      routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
      routes['GET /shortages'] = (_) {
        reports++;
        return json([]);
      };
      routes['POST /devices'] = (_) => http.Response('', 204);
      routes['POST /devices/unregister'] = (_) => http.Response('', 204);
    });

    Iterable<http.Request> sent(String path) => requests.where((r) => r.url.path == path);

    testWidgets('register the phone, and unregister it while still logged in', (tester) async {
      await start(tester);
      expect(jsonDecode(sent('/devices').single.body), {'fid': 'fid1'});

      await tester.tap(find.byTooltip('Çıkış yap'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Çıkış yap'));
      await tester.pumpAndSettle();

      expect(jsonDecode(sent('/devices/unregister').single.body), {'fid': 'fid1'});
      expect(sent('/devices/unregister').single.headers['Authorization'], 'Bearer access');
      expect(find.text('Giriş yap'), findsOneWidget);

      routes['POST /auth/login'] = (_) => json({'accessToken': 'a2', 'refreshToken': 'r2'});
      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'deneme123');
      await tester.tap(find.text('Giriş yap'));
      await tester.pumpAndSettle();
      expect(sent('/devices').last.headers['Authorization'], 'Bearer a2');
      expect(sent('/devices'), hasLength(2));
    });

    testWidgets('are shown while the app is open and reload the reports', (tester) async {
      await start(tester);
      final before = reports;
      fake.receive('Bitti: Süt');
      await tester.pumpAndSettle();
      expect(find.text('Bitti: Süt'), findsOneWidget);
      expect(reports, before + 1);
    });

    testWidgets('do not block the app when the server refuses the phone', (tester) async {
      routes['POST /devices'] = (_) => json({'code': 'server_error'}, 500);
      await start(tester);
      expect(find.text('Onay bekleyenler'), findsOneWidget);
    });
  });

  group('reporting a shortage', () {
    late List<Map<String, dynamic>> open;

    Map<String, dynamic> report(String level, [String status = 'Reported']) => {
      'id': 'r1',
      'productId': 'p1',
      'productName': 'Süt',
      'unit': 'Liter',
      'requestedQty': 1,
      'note': null,
      'level': level,
      'status': status,
      'reportedBy': 'Ali Barista',
      'reportedAt': '2026-01-05T09:30:00Z',
    };

    setUp(() {
      open = [];
      routes['GET /memberships'] = (_) => json([membership('Staff', 'Active')]);
      routes['GET /products'] = (_) => json([
        product('p1', 'Süt', 'İçecek'),
        product('p2', 'Peçete', 'Sarf'),
        {...product('p3', 'Eski ürün', 'Sarf'), 'isActive': false},
        for (var i = 0; i < 5; i++) product('f$i', 'Şurup $i', 'Şurup'),
      ]);
      routes['GET /shortages'] = (_) => json(open);
      routes['GET /shortages/frequent'] = (_) => json(['p1', 'p3', for (var i = 0; i < 5; i++) 'f$i']);
    });

    testWidgets('takes a tap on a frequent product and one on the level', (tester) async {
      routes['POST /shortages'] = (_) {
        open = [report('Out')];
        return json(open.single);
      };
      await start(tester);
      expect(find.text('Peçete'), findsNothing); // Not a frequent one.
      expect(find.text('Eski ürün'), findsNothing);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bitti'));
      await tester.pumpAndSettle();

      final body = requests.singleWhere((r) => r.method == 'POST').body;
      expect(jsonDecode(body), {'productId': 'p1', 'level': 'Out', 'quantity': 1.0, 'note': ''});
      expect(find.text('Süt: Bitti. Müdür onayı bekleniyor.'), findsOneWidget);
      expect(find.text('Bitti · Onay bekliyor'), findsOneWidget);
    });

    testWidgets('starts with all products while few have been reported', (tester) async {
      routes['GET /shortages/frequent'] = (_) => json(['p1']);
      await start(tester);
      expect(find.text('Peçete'), findsOneWidget);
    });

    testWidgets('does not reopen the keyboard after a search', (tester) async {
      routes['POST /shortages'] = (_) => json(report('Low'));
      await start(tester);
      await tester.enterText(find.byType(TextField), 'sut');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Azaldı'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('only offers to raise an open low report', (tester) async {
      open = [report('Low')];
      await start(tester);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Zaten bildirildi: Ali Barista'), findsOneWidget);
      expect(find.text('Tamamen bitti'), findsOneWidget);
      expect(find.text('Azaldı'), findsNothing);
    });

    testWidgets('tells who was faster', (tester) async {
      routes['POST /shortages'] = (_) => json({'code': 'already_reported', 'report': report('Out')}, 409);
      await start(tester);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Azaldı'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Zaten bildirildi: Ali Barista'), findsOneWidget);
    });

    testWidgets('can be retried when the products did not load', (tester) async {
      final load = routes['GET /shortages']!;
      routes['GET /shortages'] = (_) => throw http.ClientException('offline');
      await start(tester);
      expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);

      routes['GET /shortages'] = load;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.text('Süt'), findsOneWidget);
    });

    testWidgets('keeps the sheet open when sending fails', (tester) async {
      routes['POST /shortages'] = (_) => throw http.ClientException('offline');
      await start(tester);

      await tester.tap(find.text('Süt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Artır'));
      await tester.tap(find.text('Azaldı'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
      expect(find.widgetWithText(TextField, '2'), findsOneWidget);
    });
  });

  group('approving reports', () {
    late List<Map<String, dynamic>> open;

    Map<String, dynamic> report(String id, String name, String level, {String status = 'Reported', String? note}) => {
      'id': id,
      'productId': 'p$id',
      'productName': name,
      'unit': 'Liter',
      'requestedQty': 2.5,
      'note': note,
      'level': level,
      'status': status,
      'reportedBy': 'Ali Barista',
      'reportedAt': '2026-01-05T09:30:00Z',
    };

    setUp(() {
      open = [
        report('r1', 'Soda', 'Low'),
        report('r2', 'Süt', 'Out', note: 'Akşama yetmez'),
        report('r3', 'Peçete', 'Low', status: 'Approved'),
      ];
      routes['GET /memberships'] = (_) => json([membership('Manager', 'Active')]);
      routes['GET /shortages'] = (_) => json(open);
    });

    Future<void> openScreen(WidgetTester tester) async {
      await start(tester);
      expect(find.text('2 bildirim · 1 ürün bitti'), findsOneWidget);
      await tester.tap(find.text('Onay bekleyenler'));
      await tester.pumpAndSettle();
    }

    testWidgets('puts finished products first and approves a changed quantity', (tester) async {
      routes['POST /shortages/r2/approve'] = (_) {
        open.removeAt(1);
        return http.Response('', 204);
      };
      await openScreen(tester);
      expect(find.text('Peçete'), findsNothing); // Approved already.
      expect(find.text('Not: Akşama yetmez'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Süt')).dy, lessThan(tester.getTopLeft(find.text('Soda')).dy));

      await tester.tap(find.byTooltip('Artır').first);
      await tester.tap(find.text('Onayla').first);
      await tester.pumpAndSettle();

      expect(jsonDecode(requests.singleWhere((r) => r.method == 'POST').body), {'quantity': 3.5});
      expect(find.text('Süt onaylandı: 3,5 L'), findsOneWidget);
      expect(find.text('Süt'), findsNothing);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(find.text('1 bildirim'), findsOneWidget);
    });

    testWidgets('rejects only after a confirmation', (tester) async {
      routes['POST /shortages/r2/reject'] = (_) {
        open.removeAt(1);
        return http.Response('', 204);
      };
      await openScreen(tester);

      await tester.tap(find.text('Reddet').first);
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Reddet'));
      await tester.pumpAndSettle();

      expect(find.text('Süt reddedildi.'), findsOneWidget);
      expect(find.text('Süt'), findsNothing);
    });

    testWidgets('reloads when another manager was faster', (tester) async {
      await openScreen(tester);
      routes['POST /shortages/r2/approve'] = (_) {
        open.removeAt(1);
        return json({'code': 'status_changed'}, 409);
      };

      await tester.tap(find.text('Onayla').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('başkası tarafından değiştirilmiş'), findsOneWidget);
      expect(find.text('Süt'), findsNothing);
    });

    testWidgets('does not send an invalid quantity', (tester) async {
      await openScreen(tester);
      await tester.enterText(find.byType(TextField).first, '0');
      await tester.tap(find.text('Onayla').first);
      await tester.pumpAndSettle();

      expect(find.text('Geçerli bir miktar yaz.'), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
    });
  });

  testWidgets('start-up without a connection can be retried', (tester) async {
    routes['GET /memberships'] = (_) => throw http.ClientException('offline');
    await start(tester);
    expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
    expect(store.tokens, isNotNull); // Still logged in.

    routes['GET /memberships'] = (_) => json([membership('Owner', 'Active')]);
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Deneme Kafe  Antares', findRichText: true), findsOneWidget);
  });

  group('expired access token', () {
    http.Response protected(http.Request r) =>
        r.headers['Authorization'] == 'Bearer new' ? json([]) : http.Response('', 401);

    test('is renewed once for simultaneous requests', () async {
      routes = {
        'GET /products': protected,
        'GET /suppliers': protected,
        'POST /auth/refresh': (_) => json({'accessToken': 'new', 'refreshToken': 'new-refresh'}),
      };
      final api = Api(client(), store);
      await api.restore();

      await Future.wait([api.get('/products'), api.get('/suppliers')]);

      expect(requests.where((r) => r.url.path == '/auth/refresh'), hasLength(1));
      expect(store.tokens?.refresh, 'new-refresh');
    });

    test('ends the session when it cannot be renewed', () async {
      routes = {
        'GET /products': protected,
        'POST /auth/refresh': (_) => json({'code': 'invalid_refresh_token'}, 401),
      };
      var lost = false;
      final api = Api(client(), store)..onSessionLost = () => lost = true;
      await api.restore();

      await expectLater(
        api.get('/products'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'session_expired')),
      );

      expect(lost, isTrue);
      expect(store.tokens, isNull);
    });
  });

  test('search ignores case and Turkish accents', () {
    expect(searchKey('SÜT'), searchKey('süt'));
    expect(searchKey('Çilek IŞIK İçecek'), 'cilek isik icecek');
  });
}
