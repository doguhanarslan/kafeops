import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../widgets.dart';

final joinCodeProvider = FutureProvider.autoDispose(
  (ref) async => (await ref.watch(apiProvider).get('/branch/join-code') as Map<String, dynamic>)['joinCode'] as String,
);

class JoinCodeScreen extends ConsumerWidget {
  const JoinCodeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> regenerate() async {
      final sure = await confirm(
        context,
        title: 'Kod yenilensin mi?',
        text: 'Eski kod artık çalışmayacak. Şubedeki mevcut ekip etkilenmez.',
        action: 'Yenile',
      );
      if (!sure || !context.mounted) return;
      await tryRun(context, () async {
        await ref.read(apiProvider).post('/branch/join-code/regenerate');
        ref.invalidate(joinCodeProvider);
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Katılım kodu')),
      body: AsyncList(
        value: ref.watch(joinCodeProvider),
        onRefresh: () => ref.refresh(joinCodeProvider.future),
        builder: (code) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Ekibin bu kodla şubeye katılma isteği gönderir. Onaylamadan kimse içeri giremez.'),
            const SizedBox(height: 32),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(
                code,
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(letterSpacing: 6, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) showMessage(context, 'Kod kopyalandı.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Kopyala'),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: regenerate, child: const Text('Kodu yenile')),
          ],
        ),
      ),
    );
  }
}
