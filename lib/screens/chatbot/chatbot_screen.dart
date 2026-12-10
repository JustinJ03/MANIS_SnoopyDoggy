import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../services/chatbot_client.dart';
import '../../widgets/readable.dart';
import '../../widgets/status_label.dart';

enum _LogFilter { all, unreviewed, wrong, ok }

enum _WorkspaceTab { logs, faqs }

class _FaqDraft {
  const _FaqDraft({required this.question, required this.answer});
  final String question;
  final String answer;
}

/// UI-09 Chatbot and FAQ (`4:241`, `28:377`, `28:231`, `28:281`, `208:164`).
class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  var _tab = _WorkspaceTab.logs;
  List<ChatMessageLog> _logs = [];
  var _logLimit = logPageSize;
  List<FaqEntry> _faqs = [];
  var _loading = true;
  String? _error;
  _LogFilter _filter = _LogFilter.all;
  var _logQuery = '';
  var _faqQuery = '';
  final _logSearchController = TextEditingController();
  final _faqSearchController = TextEditingController();
  String? _faqNotice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _logSearchController.dispose();
    _faqSearchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(botAdminRepositoryProvider);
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
    final draft = await Navigator.of(context, rootNavigator: true)
        .push<_FaqDraft>(
          MaterialPageRoute(
            builder: (_) => FaqEditorScreen(existing: existing),
          ),
        );
    if (draft == null || !mounted) return;
    try {
      final entry = await ref
          .read(botAdminRepositoryProvider)
          .saveFaq(
            id: existing?.id,
            question: draft.question,
            answer: draft.answer,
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
        _faqNotice = 'FAQ saved.';
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to save FAQ entry.')),
      );
    }
  }

  Future<void> _deleteFaq(FaqEntry faq) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteFaqDialog(question: faq.question),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(botAdminRepositoryProvider).deleteFaq(faq.id);
      if (!mounted) return;
      setState(() {
        _faqs = _faqs.where((f) => f.id != faq.id).toList();
        _faqNotice = 'FAQ deleted.';
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to delete FAQ entry.')),
      );
    }
  }

  List<ChatMessageLog> get _filteredLogs {
    final byStatus = switch (_filter) {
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
                  l.sender == MessageSender.bot &&
                  l.feedback == ReplyVerdict.ok,
            )
            .toList(),
    };
    final q = _logQuery.trim().toLowerCase();
    if (q.isEmpty) return byStatus;
    return [
      for (final l in byStatus)
        if (l.content.toLowerCase().contains(q) ||
            (l.customerName?.toLowerCase().contains(q) ?? false) ||
            (l.whatsappPhone?.toLowerCase().contains(q) ?? false))
          l,
    ];
  }

  List<FaqEntry> get _filteredFaqs {
    final q = _faqQuery.trim().toLowerCase();
    if (q.isEmpty) return _faqs;
    return [
      for (final f in _faqs)
        if (f.question.toLowerCase().contains(q) ||
            f.answer.toLowerCase().contains(q))
          f,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chatbot and FAQ'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(CupertinoIcons.refresh),
          ),
        ],
      ),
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
          : Readable(
              builder: (_, insets) => RefreshIndicator(
                onRefresh: _load,
                child: _tab == _WorkspaceTab.logs
                    ? _buildLogsList(context, c, text, insets, largeText)
                    : _buildFaqsList(context, c, text, insets, largeText),
              ),
            ),
    );
  }

  Widget _tabSwitcher(ManisColors c, TextTheme text, bool largeText) {
    Widget seg(String label, _WorkspaceTab target) {
      final selected = _tab == target;
      return Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? c.blush : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _tab = target),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: text.labelLarge?.copyWith(
                      color: selected ? c.inkOnBlush : c.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(25),
      ),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                seg('Chat Logs', _WorkspaceTab.logs),
                const SizedBox(height: 4),
                seg('FAQ Entries', _WorkspaceTab.faqs),
              ],
            )
          : Row(
              children: [
                Expanded(child: seg('Chat Logs', _WorkspaceTab.logs)),
                const SizedBox(width: 4),
                Expanded(child: seg('FAQ Entries', _WorkspaceTab.faqs)),
              ],
            ),
    );
  }

  Widget _buildLogsList(
    BuildContext context,
    ManisColors c,
    TextTheme text,
    EdgeInsets insets,
    bool largeText,
  ) {
    final logs = _filteredLogs;
    final canLoadMore = _logs.length >= _logLimit;
    final extraTail = logs.isEmpty ? 1 : (canLoadMore ? 1 : 0);

    return ListView.separated(
      padding: insets,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: 1 + logs.length + extraTail,
      separatorBuilder: (_, _) => const SizedBox(height: ManisSpace.s3),
      itemBuilder: (_, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _tabSwitcher(c, text, largeText),
              const SizedBox(height: ManisSpace.s3),
              TextField(
                controller: _logSearchController,
                onChanged: (v) => setState(() => _logQuery = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search customer conversations…',
                  hintStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
                  prefixIcon: const Icon(CupertinoIcons.search),
                ),
              ),
              const SizedBox(height: ManisSpace.s2),
              Wrap(
                spacing: ManisSpace.s2,
                runSpacing: ManisSpace.s2,
                children: [
                  for (final f in _LogFilter.values)
                    _FilterChipPill(
                      label: switch (f) {
                        _LogFilter.all => 'All',
                        _LogFilter.unreviewed => 'Unreviewed',
                        _LogFilter.wrong => 'Flagged',
                        _LogFilter.ok => 'OK',
                      },
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                ],
              ),
            ],
          );
        }

        if (logs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: ManisSpace.s8),
            child: Center(child: Text('No chat messages match.')),
          );
        }

        final logIndex = index - 1;
        if (logIndex == logs.length) {
          return Center(
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
              onPressed: _loadOlder,
              child: const Text('Load older messages'),
            ),
          );
        }

        final log = logs[logIndex];
        return _ChatLogCard(
          log: log,
          onMark: _markFeedback,
          onUpdateFaq: () => setState(() => _tab = _WorkspaceTab.faqs),
        );
      },
    );
  }

  Widget _buildFaqsList(
    BuildContext context,
    ManisColors c,
    TextTheme text,
    EdgeInsets insets,
    bool largeText,
  ) {
    final faqs = _filteredFaqs;
    return ListView.separated(
      padding: insets,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: 1 + (faqs.isEmpty ? 1 : faqs.length),
      separatorBuilder: (_, _) => const SizedBox(height: ManisSpace.s3),
      itemBuilder: (_, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _tabSwitcher(c, text, largeText),
              const SizedBox(height: ManisSpace.s3),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: ManisSpace.s2,
                runSpacing: ManisSpace.s2,
                children: [
                  Text('Knowledge base', style: text.titleSmall),
                  FilledButton(
                    onPressed: () => _openFaqEditor(),
                    child: const Text('+ Add FAQ'),
                  ),
                ],
              ),
              const SizedBox(height: ManisSpace.s2),
              TextField(
                controller: _faqSearchController,
                onChanged: (v) => setState(() => _faqQuery = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search FAQ questions…',
                  hintStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
                  prefixIcon: const Icon(CupertinoIcons.search),
                ),
              ),
              if (_faqNotice case final msg?) ...[
                const SizedBox(height: ManisSpace.s3),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.successSoft,
                    borderRadius: BorderRadius.circular(ManisRadius.sm),
                  ),
                  child: Text(
                    msg,
                    style: text.labelLarge?.copyWith(
                      color: c.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          );
        }

        if (faqs.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: ManisSpace.s8),
            child: Center(
              child: Text(
                _faqQuery.trim().isEmpty
                    ? 'No FAQ entries yet. Tap + Add FAQ.'
                    : 'No FAQ entries match "${_faqQuery.trim()}".',
              ),
            ),
          );
        }

        final faq = faqs[index - 1];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(ManisSpace.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(faq.question, style: text.titleSmall),
                const SizedBox(height: ManisSpace.s1),
                Text(
                  faq.answer,
                  style: text.bodyMedium?.copyWith(color: c.inkMuted),
                ),
                const SizedBox(height: ManisSpace.s2),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: ManisSpace.s2,
                  runSpacing: ManisSpace.s2,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.action,
                        side: BorderSide(color: c.lineStrong),
                      ),
                      onPressed: () => _openFaqEditor(faq),
                      child: const Text('Edit'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.danger,
                        side: BorderSide(color: c.lineStrong),
                      ),
                      onPressed: () => _deleteFaq(faq),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.blush : c.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ManisRadius.pill),
          side: selected ? BorderSide.none : BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: text.labelMedium?.copyWith(
                    color: selected ? c.inkOnBlush : c.inkMuted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatLogCard extends StatelessWidget {
  const _ChatLogCard({
    required this.log,
    required this.onMark,
    required this.onUpdateFaq,
  });

  final ChatMessageLog log;
  final Future<void> Function(ChatMessageLog, ReplyVerdict) onMark;
  final VoidCallback onUpdateFaq;

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day} $hh:$mm';
  }

  String _customerLabel(ChatMessageLog item) {
    final name = item.customerName?.trim() ?? '';
    final phone = item.whatsappPhone?.trim() ?? '';
    if (name.isNotEmpty && phone.isNotEmpty) return '$name ($phone)';
    if (name.isNotEmpty) return name;
    if (phone.isNotEmpty) return phone;
    return item.customerId;
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final isBot = log.sender == MessageSender.bot;
    final isOk = log.feedback == ReplyVerdict.ok;
    final isWrong = log.feedback == ReplyVerdict.wrong;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ManisSpace.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ManisSpace.s2,
              runSpacing: ManisSpace.s1,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_customerLabel(log), style: text.titleSmall),
                    Text(
                      'WhatsApp conversation · ${_formatTime(log.createdAt)}',
                      style: text.bodySmall,
                    ),
                  ],
                ),
                if (isBot)
                  StatusLabel(
                    isWrong
                        ? 'Flagged'
                        : (isOk ? 'Reviewed OK' : 'Needs review'),
                    tone: isWrong
                        ? Tone.danger
                        : (isOk ? Tone.success : Tone.neutral),
                  ),
              ],
            ),
            const SizedBox(height: ManisSpace.s2),
            const Divider(height: 1),
            const SizedBox(height: ManisSpace.s2),
            Container(
              padding: const EdgeInsets.all(ManisSpace.s3),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(ManisRadius.sm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBot ? 'AI-generated reply' : 'Customer message',
                    style: text.labelMedium?.copyWith(
                      color: c.action,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(log.content, style: text.bodyMedium),
                ],
              ),
            ),
            if (isBot) ...[
              const SizedBox(height: ManisSpace.s2),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: ManisSpace.s2,
                runSpacing: ManisSpace.s2,
                children: [
                  Wrap(
                    spacing: ManisSpace.s2,
                    runSpacing: ManisSpace.s2,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => onMark(log, ReplyVerdict.wrong),
                        style: isWrong
                            ? OutlinedButton.styleFrom(
                                backgroundColor: c.dangerSoft,
                                foregroundColor: c.danger,
                                side: BorderSide(color: c.danger),
                              )
                            : null,
                        icon: const Icon(CupertinoIcons.xmark_circle, size: 18),
                        label: const Text('Wrong'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onMark(log, ReplyVerdict.ok),
                        style: isOk
                            ? OutlinedButton.styleFrom(
                                backgroundColor: c.successSoft,
                                foregroundColor: c.success,
                                side: BorderSide(color: c.success),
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
                  if (isWrong)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: c.blush,
                        foregroundColor: c.inkOnBlush,
                      ),
                      onPressed: onUpdateFaq,
                      child: const Text('Update FAQ →'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// UI-09B Edit answer (`28:231`) & UI-09C Add FAQ (`28:281`).
class FaqEditorScreen extends StatefulWidget {
  const FaqEditorScreen({super.key, this.existing});
  final FaqEntry? existing;

  @override
  State<FaqEditorScreen> createState() => _FaqEditorScreenState();
}

class _FaqEditorScreenState extends State<FaqEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _isNew = widget.existing == null;
  late final _question = TextEditingController(
    text: widget.existing?.question ?? '',
  );
  late final _answer = TextEditingController(
    text: widget.existing?.answer ?? '',
  );

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      _FaqDraft(question: _question.text.trim(), answer: _answer.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    final cancelBtn = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.action,
        side: BorderSide(color: c.lineStrong),
      ),
      onPressed: () => Navigator.pop(context),
      child: const Text('Cancel'),
    );
    final saveBtn = FilledButton(
      onPressed: _submit,
      child: Text(_isNew ? 'Save FAQ' : 'Save changes'),
    );

    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Add FAQ' : 'Edit answer')),
      body: Readable(
        builder: (_, insets) => Form(
          key: _form,
          child: ListView(
            padding: insets,
            children: [
              Text('CUSTOMER ASSISTANT / FAQ', style: text.labelSmall),
              const SizedBox(height: ManisSpace.s1),
              Text(
                _isNew ? 'New FAQ entry' : 'Update an answer',
                style: text.displayMedium,
              ),
              const SizedBox(height: ManisSpace.s1),
              Text(
                _isNew
                    ? 'Save this entry to add it to the FAQ knowledge base.'
                    : 'Revise the reply for this existing question.',
                style: text.bodySmall?.copyWith(fontSize: 13),
              ),
              const SizedBox(height: ManisSpace.s3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'FAQ entry',
                        style: text.titleSmall?.copyWith(fontSize: 17),
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      Text(
                        'Question',
                        style: text.labelMedium?.copyWith(
                          color: c.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextFormField(
                        key: const ValueKey('faq_question_field'),
                        controller: _question,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          hintText: 'e.g. Can I reschedule my appointment?',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                        validator: (v) => (v?.trim().isEmpty ?? true)
                            ? 'Enter a question.'
                            : null,
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      Text(
                        'Answer',
                        style: text.labelMedium?.copyWith(
                          color: c.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextFormField(
                        key: const ValueKey('faq_answer_field'),
                        controller: _answer,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 4,
                        maxLines: 6,
                        decoration: InputDecoration(
                          hintText: 'Write a clear reply for WhatsApp…',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                        validator: (v) => (v?.trim().isEmpty ?? true)
                            ? 'Enter an answer.'
                            : null,
                      ),
                      const SizedBox(height: ManisSpace.s2),
                      Text(
                        'Keep the answer short and easy to read in chat.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
              Container(
                padding: const EdgeInsets.all(ManisSpace.s3),
                decoration: BoxDecoration(
                  color: c.blushSoft,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Used in WhatsApp',
                      style: text.labelLarge?.copyWith(
                        color: c.action,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'The booking assistant can use saved FAQ answers when '
                      'replying to customers in WhatsApp.',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: ManisSpace.s4),
              if (largeText) ...[
                saveBtn,
                const SizedBox(height: ManisSpace.s2),
                cancelBtn,
              ] else
                Row(
                  children: [
                    Expanded(child: cancelBtn),
                    const SizedBox(width: ManisSpace.s2),
                    Expanded(child: saveBtn),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteFaqDialog extends StatelessWidget {
  const _DeleteFaqDialog({required this.question});
  final String question;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    final cancelBtn = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.action,
        side: BorderSide(color: c.lineStrong),
      ),
      onPressed: () => Navigator.pop(context, false),
      child: const Text('Cancel'),
    );
    final deleteBtn = FilledButton(
      onPressed: () => Navigator.pop(context, true),
      child: const Text('Delete FAQ'),
    );

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: c.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('FAQ MANAGEMENT', style: text.labelSmall),
              const SizedBox(height: ManisSpace.s2),
              Text(
                'Delete this FAQ?',
                style: text.headlineSmall?.copyWith(fontSize: 21),
              ),
              const SizedBox(height: ManisSpace.s2),
              Text(question, style: text.titleSmall),
              const SizedBox(height: ManisSpace.s2),
              Text(
                'This removes the question and answer from your FAQ list.',
                style: text.bodySmall?.copyWith(fontSize: 13),
              ),
              const SizedBox(height: ManisSpace.s4),
              if (largeText) ...[
                deleteBtn,
                const SizedBox(height: ManisSpace.s2),
                cancelBtn,
              ] else
                Row(
                  children: [
                    Expanded(child: cancelBtn),
                    const SizedBox(width: ManisSpace.s2),
                    Expanded(child: deleteBtn),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
