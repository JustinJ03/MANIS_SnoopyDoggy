import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/confirm_dialog.dart';
import '../../core/theme/manis_theme.dart';
import '../../services/chatbot_client.dart';

enum _LogFilter { all, unreviewed, wrong, ok }

class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<ChatMessageLog> _logs = [];
  var _logLimit = logPageSize;
  List<FaqEntry> _faqs = [];
  var _loading = true;
  String? _error;
  _LogFilter _filter = _LogFilter.all;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final repo = ref.read(botAdminRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.fetchLogs(limit: _logLimit),
        repo.fetchFaqs(),
      ]);
      if (!mounted) return;
      setState(() {
        _logs = results[0] as List<ChatMessageLog>;
        _faqs = results[1] as List<FaqEntry>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load bot data:\n$e';
        _loading = false;
      });
    }
  }

  /// Fetches one more page; keeps the list on screen while it loads.
  Future<void> _loadOlder() async {
    final next = _logLimit + logPageSize;
    try {
      final logs = await ref
          .read(botAdminRepositoryProvider)
          .fetchLogs(limit: next);
      if (!mounted) return;
      setState(() {
        _logLimit = next;
        _logs = logs;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't load older messages.")),
      );
    }
  }

  Future<void> _markFeedback(ChatMessageLog log, ReplyVerdict next) async {
    final target = log.feedback == next ? ReplyVerdict.unreviewed : next;
    final prev = log.feedback;
    setState(() {
      _logs = [
        for (final item in _logs)
          if (item.messageId == log.messageId)
            item.copyWith(feedback: target)
          else
            item,
      ];
    });
    try {
      await ref
          .read(botAdminRepositoryProvider)
          .setMessageFeedback(log.messageId, target);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _logs = [
          for (final item in _logs)
            if (item.messageId == log.messageId)
              item.copyWith(feedback: prev)
            else
              item,
        ];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update reply feedback.')),
      );
    }
  }

  Future<void> _openFaqEditor([FaqEntry? existing]) async {
    final formKey = GlobalKey<FormState>();
    final qCtrl = TextEditingController(text: existing?.question ?? '');
    final aCtrl = TextEditingController(text: existing?.answer ?? '');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            ManisSpace.s6,
            ManisSpace.s6,
            ManisSpace.s6,
            ManisSpace.s6 + bottom,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add FAQ entry' : 'Edit FAQ entry',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: ManisSpace.s4),
                TextFormField(
                  controller: qCtrl,
                  decoration: const InputDecoration(labelText: 'Question'),
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'Enter a question.' : null,
                ),
                const SizedBox(height: ManisSpace.s3),
                TextFormField(
                  controller: aCtrl,
                  decoration: const InputDecoration(labelText: 'Answer'),
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 4,
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'Enter an answer.' : null,
                ),
                const SizedBox(height: ManisSpace.s4),
                FilledButton(
                  onPressed: () {
                    if (formKey.currentState!.validate()) {
                      Navigator.pop(ctx, true);
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (saved == true && mounted) {
      try {
        final entry = await ref
            .read(botAdminRepositoryProvider)
            .saveFaq(
              id: existing?.id,
              question: qCtrl.text.trim(),
              answer: aCtrl.text.trim(),
            );
        if (!mounted) return;
        setState(() {
          if (existing == null) {
            _faqs = [entry, ..._faqs];
          } else {
            _faqs = [
              for (final f in _faqs)
                if (f.id == entry.id) entry else f,
            ];
          }
        });
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to save FAQ entry.')),
        );
      }
    }

    qCtrl.dispose();
    aCtrl.dispose();
  }

  Future<void> _deleteFaq(FaqEntry faq) async {
    final ok = await confirmAction(
      context,
      title: 'Delete FAQ?',
      message: 'Remove "${faq.question}" from the bot knowledge base?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(botAdminRepositoryProvider).deleteFaq(faq.id);
      if (!mounted) return;
      setState(() => _faqs = _faqs.where((f) => f.id != faq.id).toList());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to delete FAQ entry.')),
      );
    }
  }

  List<ChatMessageLog> get _filteredLogs => switch (_filter) {
    _LogFilter.all => _logs,
    _LogFilter.unreviewed =>
      _logs
          .where(
            (l) =>
                l.sender == MessageSender.bot &&
                l.feedback == ReplyVerdict.unreviewed,
          )
          .toList(),
    _LogFilter.wrong =>
      _logs
          .where(
            (l) =>
                l.sender == MessageSender.bot &&
                l.feedback == ReplyVerdict.wrong,
          )
          .toList(),
    _LogFilter.ok =>
      _logs
          .where(
            (l) =>
                l.sender == MessageSender.bot && l.feedback == ReplyVerdict.ok,
          )
          .toList(),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bot Logs & FAQ'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(CupertinoIcons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Conversations'),
            Tab(text: 'FAQ'),
          ],
        ),
      ),
      floatingActionButton: _tabs.index == 1
          ? FloatingActionButton.extended(
              onPressed: () => _openFaqEditor(),
              icon: const Icon(CupertinoIcons.add),
              label: const Text('Add FAQ'),
            )
          : null,
      body: _loading
          ? const Center(child: CupertinoActivityIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: ManisSpace.s3),
                    FilledButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              ),
            )
          : TabBarView(
              controller: _tabs,
              children: [
                _LogsTab(
                  logs: _filteredLogs,
                  filter: _filter,
                  onFilterChanged: (f) => setState(() => _filter = f),
                  onMark: _markFeedback,
                  onRefresh: _load,
                  // A full page means older messages may exist.
                  onLoadMore: _logs.length >= _logLimit ? _loadOlder : null,
                  theme: theme,
                  colors: colors,
                ),
                _FaqTab(
                  faqs: _faqs,
                  onEdit: _openFaqEditor,
                  onDelete: _deleteFaq,
                  onRefresh: _load,
                  theme: theme,
                ),
              ],
            ),
    );
  }
}

class _LogsTab extends StatelessWidget {
  const _LogsTab({
    required this.logs,
    required this.filter,
    required this.onFilterChanged,
    required this.onMark,
    required this.onRefresh,
    required this.onLoadMore,
    required this.theme,
    required this.colors,
  });

  final List<ChatMessageLog> logs;

  /// Null when every message is already loaded.
  final VoidCallback? onLoadMore;
  final _LogFilter filter;
  final ValueChanged<_LogFilter> onFilterChanged;
  final Future<void> Function(ChatMessageLog, ReplyVerdict) onMark;
  final Future<void> Function() onRefresh;
  final ThemeData theme;
  final ColorScheme colors;

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day} $hh:$mm';
  }

  String _customerLabel(ChatMessageLog log) {
    final name = log.customerName?.trim() ?? '';
    final phone = log.whatsappPhone?.trim() ?? '';
    if (name.isNotEmpty && phone.isNotEmpty) return '$name ($phone)';
    if (name.isNotEmpty) return name;
    if (phone.isNotEmpty) return phone;
    return log.customerId;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: ManisSpace.s4,
            vertical: ManisSpace.s2,
          ),
          child: Row(
            children: [
              for (final f in _LogFilter.values) ...[
                ChoiceChip(
                  label: Text(switch (f) {
                    _LogFilter.all => 'All',
                    _LogFilter.unreviewed => 'Unreviewed',
                    _LogFilter.wrong => 'Wrong',
                    _LogFilter.ok => 'OK',
                  }),
                  selected: filter == f,
                  onSelected: (_) => onFilterChanged(f),
                ),
                const SizedBox(width: ManisSpace.s2),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: logs.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 120),
                      Center(child: Text('No chat messages match.')),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(ManisSpace.s4),
                    itemCount: logs.length + (onLoadMore == null ? 0 : 1),
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: ManisSpace.s3),
                    itemBuilder: (_, i) {
                      if (i == logs.length) {
                        return Center(
                          child: TextButton(
                            onPressed: onLoadMore,
                            child: const Text('Load older messages'),
                          ),
                        );
                      }
                      final log = logs[i];
                      final isBot = log.sender == MessageSender.bot;
                      final isOk = log.feedback == ReplyVerdict.ok;
                      final isWrong = log.feedback == ReplyVerdict.wrong;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(ManisSpace.s4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Wrap, not Row: reflows at 200 % text (NFR-03).
                              Wrap(
                                spacing: ManisSpace.s2,
                                runSpacing: ManisSpace.s1,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Chip(
                                    label: Text(isBot ? 'Bot' : 'Customer'),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  Text(
                                    _customerLabel(log),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  Text(
                                    _formatTime(log.createdAt),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: ManisSpace.s2),
                              Text(
                                log.content,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: isBot ? null : FontWeight.w600,
                                ),
                              ),
                              if (isBot) ...[
                                const SizedBox(height: ManisSpace.s3),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  runSpacing: ManisSpace.s2,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          onMark(log, ReplyVerdict.wrong),
                                      style: isWrong
                                          ? OutlinedButton.styleFrom(
                                              backgroundColor:
                                                  colors.errorContainer,
                                              foregroundColor:
                                                  colors.onErrorContainer,
                                            )
                                          : null,
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle,
                                        size: 18,
                                      ),
                                      label: const Text('Wrong'),
                                    ),
                                    const SizedBox(width: ManisSpace.s2),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          onMark(log, ReplyVerdict.ok),
                                      style: isOk
                                          ? OutlinedButton.styleFrom(
                                              backgroundColor:
                                                  colors.primaryContainer,
                                              foregroundColor:
                                                  colors.onPrimaryContainer,
                                            )
                                          : null,
                                      icon: const Icon(
                                        CupertinoIcons.check_mark_circled,
                                        size: 18,
                                      ),
                                      label: const Text('OK'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _FaqTab extends StatelessWidget {
  const _FaqTab({
    required this.faqs,
    required this.onEdit,
    required this.onDelete,
    required this.onRefresh,
    required this.theme,
  });

  final List<FaqEntry> faqs;
  final ValueChanged<FaqEntry> onEdit;
  final ValueChanged<FaqEntry> onDelete;
  final Future<void> Function() onRefresh;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: faqs.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 120),
                Center(child: Text('No FAQ entries yet. Tap Add FAQ.')),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                ManisSpace.s4,
                ManisSpace.s4,
                ManisSpace.s4,
                88,
              ),
              itemCount: faqs.length,
              separatorBuilder: (_, _) => const SizedBox(height: ManisSpace.s3),
              itemBuilder: (_, i) {
                final faq = faqs[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(ManisSpace.s4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                faq.question,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit FAQ',
                              onPressed: () => onEdit(faq),
                              icon: const Icon(CupertinoIcons.pencil, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Delete FAQ',
                              onPressed: () => onDelete(faq),
                              icon: const Icon(CupertinoIcons.trash, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: ManisSpace.s1),
                        Text(faq.answer, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
