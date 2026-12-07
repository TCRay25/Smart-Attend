import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import 'widgets.dart';

class OfflineQueueScreen extends StatefulWidget {
  const OfflineQueueScreen({super.key});

  @override
  State<OfflineQueueScreen> createState() => _OfflineQueueScreenState();
}

class _OfflineQueueScreenState extends State<OfflineQueueScreen> {
  late Future<List<PendingProof>> _future;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().pendingProofs();
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    final synced = await context.read<AppState>().syncOffline();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _future = context.read<AppState>().pendingProofs();
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$synced proof(s) synced.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('offline_queue', language)),
        actions: [
          IconButton(
            onPressed: _syncing ? null : _sync,
            icon: _syncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<PendingProof>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          final proofs = snapshot.data ?? const [];
          if (proofs.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: EmptyState(
                icon: Icons.cloud_done_outlined,
                message: 'No offline proofs waiting.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            itemCount: proofs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final proof = proofs[index];
              return SectionCard(
                child: Row(
                  children: [
                    const Icon(Icons.offline_pin_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Session ${proof.sessionId.substring(0, proof.sessionId.length >= 8 ? 8 : proof.sessionId.length)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${Fmt.dateTime(proof.createdAt)} · ${proof.presenceState.value} (${proof.positioningMethod})',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          if (proof.lastError.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              proof.lastError,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.absent,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text('${proof.attempts}×'),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
