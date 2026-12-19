import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';

final productsProvider = FutureProvider.autoDispose(
  (ref) async => parseList(await ref.watch(apiProvider).get('/products'), Product.fromJson),
);

final suppliersProvider = FutureProvider.autoDispose(
  (ref) async => parseList(await ref.watch(apiProvider).get('/suppliers'), Supplier.fromJson),
);
