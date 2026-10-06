import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/content_providers.dart';
import 'admin_widgets.dart';

/// The festival list.
///
/// Leads with how far each festival's date table reaches, because that is the
/// thing that expires and the reason this screen exists. A festival dated
/// through 2027 in 2028 is not broken — it quietly stops having a countdown,
/// which is exactly the kind of failure nobody notices from inside the app.
class AdminFestivalListScreen extends ConsumerWidget {
  const AdminFestivalListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<AdminRecord<FestivalModel>>> records =
        ref.watch(adminFestivalsProvider);
    final Set<int> calendarYears =
        ref.watch(adminCalendarYearsProvider).value ?? const <int>{};
    final int thisYear = DateTime.now().year;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Festivals'),
        actions: <Widget>[
          IconButton(
            tooltip: 'New festival',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.go(AppRoutes.adminFestivalNew),
          ),
        ],
      ),
      body: records.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, StackTrace stack) =>
            const ErrorState(message: 'Festivals could not be loaded.'),
        data: (List<AdminRecord<FestivalModel>> items) {
          final int? lastYear = calendarYears.isEmpty
              ? null
              : calendarYears.reduce((int a, int b) => a > b ? a : b);

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageH,
              AppSpacing.lg,
              AppSpacing.pageH,
              AppSpacing.huge,
            ),
            itemCount: items.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: AdminNotice(
                    icon: Icons.event_note_rounded,
                    tint: lastYear != null && lastYear <= thisYear
                        ? AppColors.warning
                        : null,
                    message: lastYear == null
                        ? 'No festival has any dates.'
                        : 'The calendar is dated through $lastYear. Dates are '
                            'authored per year against a published panchang — '
                            'they cannot be computed, and a date that is wrong by '
                            'a day is indistinguishable from a right one until '
                            'somebody misses the festival.',
                  ),
                );
              }

              final AdminRecord<FestivalModel> record = items[index - 1];
              return _FestivalRow(record: record, calendarYears: calendarYears);
            },
          );
        },
      ),
    );
  }
}

class _FestivalRow extends StatelessWidget {
  const _FestivalRow({required this.record, required this.calendarYears});

  final AdminRecord<FestivalModel> record;
  final Set<int> calendarYears;

  @override
  Widget build(BuildContext context) {
    final FestivalModel festival = record.value;
    final int? last = festival.lastKnownYear;

    // "Behind the rest of the calendar" is the state worth flagging: it is
    // invisible in the app and means this one festival alone loses its
    // countdown a year early.
    final bool behind = calendarYears.isNotEmpty &&
        last != null &&
        last < calendarYears.reduce((int a, int b) => a > b ? a : b);

    return AppCard(
      onTap: () => context.go(AppRoutes.adminFestivalEdit(festival.id)),
      child: Row(
        children: <Widget>[
          Text(festival.emoji, style: const TextStyle(fontSize: 26)),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(festival.title, style: context.text.titleSmall),
                Text(
                  festival.hasDates
                      ? 'Dated ${festival.knownYears.first}–$last · '
                          '${festival.itemCount} verses'
                      : 'No dates · ${festival.lunarRule}',
                  style: context.text.bodySmall?.copyWith(
                    color: behind || !festival.hasDates
                        ? AppColors.warning
                        : null,
                  ),
                ),
              ],
            ),
          ),
          PublishBadge(record.state),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Editor
// ---------------------------------------------------------------------------

/// The festival editor.
class AdminFestivalEditorScreen extends ConsumerStatefulWidget {
  const AdminFestivalEditorScreen({this.festivalId, super.key});

  final String? festivalId;

  bool get isNew => festivalId == null;

  @override
  ConsumerState<AdminFestivalEditorScreen> createState() =>
      _AdminFestivalEditorScreenState();
}

class _AdminFestivalEditorScreenState
    extends ConsumerState<AdminFestivalEditorScreen> {
  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{};

  /// The date table, held as state rather than as text so a year can be added
  /// or removed without reparsing a blob — and so [FestivalValidator] can check
  /// it live as it changes.
  final Map<int, DateTime> _dates = <int, DateTime>{};

  final List<FestivalObservance> _observances = <FestivalObservance>[];

  String? _categoryId;
  List<Color> _gradient = const <Color>[];
  bool _loaded = false;
  List<ValidationIssue> _issues = const <ValidationIssue>[];

  TextEditingController _field(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    for (final TextEditingController controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _seed(FestivalModel festival) {
    if (_loaded) return;
    _loaded = true;

    _field('id').text = festival.id;
    _field('title').text = festival.title;
    _field('sanskritTitle').text = festival.sanskritTitle;
    _field('subtitle').text = festival.subtitle;
    _field('description').text = festival.description;
    _field('emoji').text = festival.emoji;
    _field('order').text = '${festival.order}';
    _field('lunarRule').text = festival.lunarRule;
    _field('durationDays').text = '${festival.durationDays}';
    _field('greeting').text = festival.greeting;
    _field('contentIds').text = AdminListField.format(festival.contentIds);

    _dates.addAll(festival.dates);
    _observances.addAll(festival.observances);
    _categoryId = festival.categoryId;
    _gradient = festival.gradient;
  }

  FestivalModel _draft() => FestivalModel(
        id: _field('id').text.trim(),
        title: _field('title').text.trim(),
        sanskritTitle: _field('sanskritTitle').text.trim(),
        subtitle: _field('subtitle').text.trim(),
        description: _field('description').text.trim(),
        emoji: _field('emoji').text.trim(),
        order: int.tryParse(_field('order').text.trim()) ?? 0,
        lunarRule: _field('lunarRule').text.trim(),
        dates: Map<int, DateTime>.from(_dates),
        durationDays: int.tryParse(_field('durationDays').text.trim()) ?? 1,
        categoryId: _categoryId,
        contentIds: AdminListField.parse(_field('contentIds').text),
        observances: List<FestivalObservance>.from(_observances),
        greeting: _field('greeting').text.trim(),
        gradient: _gradient,
      );

  /// Runs the date checks as the table changes, so a transposed digit is caught
  /// while it is still on screen rather than at save time.
  void _revalidateDates() {
    final Set<int> calendarYears =
        ref.read(adminCalendarYearsProvider).value ?? const <int>{};
    setState(() {
      _issues = FestivalValidator.validateDates(
        _draft(),
        calendarYears: calendarYears,
      );
    });
  }

  Future<void> _addYear() async {
    final int nextYear = _dates.isEmpty
        ? DateTime.now().year
        : _dates.keys.reduce((int a, int b) => a > b ? a : b) + 1;

    // Seed the picker with roughly where a lunisolar date would land — 11 days
    // earlier than last year — so the common case is a small correction rather
    // than hunting through a calendar.
    final DateTime? previous = _dates[nextYear - 1];
    final DateTime initial = previous == null
        ? DateTime(nextYear, 1)
        : DateTime(nextYear, previous.month, previous.day)
            .subtract(const Duration(days: 11));

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(nextYear),
      lastDate: DateTime(nextYear, 12, 31),
      helpText: 'Date for $nextYear',
    );

    if (picked == null) return;
    _dates[nextYear] = DateTime(picked.year, picked.month, picked.day);
    _revalidateDates();
  }

  Future<void> _editYear(int year) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dates[year]!,
      firstDate: DateTime(year),
      lastDate: DateTime(year, 12, 31),
      helpText: 'Date for $year',
    );

    if (picked == null) return;
    _dates[year] = DateTime(picked.year, picked.month, picked.day);
    _revalidateDates();
  }

  void _removeYear(int year) {
    _dates.remove(year);
    _revalidateDates();
  }

  Future<void> _save() async {
    final FestivalModel draft = _draft();

    final List<AdminRecord<FestivalModel>> existing =
        ref.read(adminFestivalsProvider).value ??
            const <AdminRecord<FestivalModel>>[];

    final List<ValidationIssue> issues = FestivalValidator.validate(
      draft,
      festivalIds:
          existing.map((AdminRecord<FestivalModel> r) => r.id).toSet(),
      contentIds:
          ref.read(adminAllContentIdsProvider).value ?? const <String>{},
      categoryIds: (ref.read(categoriesProvider).value ??
              const <CategoryModel>[])
          .map((CategoryModel c) => c.id)
          .toSet(),
      calendarYears:
          ref.read(adminCalendarYearsProvider).value ?? const <int>{},
      isNew: widget.isNew,
    );
    setState(() => _issues = issues);

    if (issues.hasErrors) {
      context.showSnack('Fix the errors before saving.',
          icon: Icons.error_outline_rounded);
      return;
    }

    final bool saved = await ref
        .read(adminSaveProvider.notifier)
        .saveFestival(draft, isNew: widget.isNew);

    if (!mounted) return;
    if (saved) {
      context.showSnack('Published.', icon: Icons.cloud_done_rounded);
      context.go(AppRoutes.adminFestivals);
    } else {
      context.showSnack(
        ref.read(adminSaveProvider).errorMessage ?? 'Could not save.',
        icon: Icons.error_outline_rounded,
        duration: const Duration(seconds: 5),
      );
    }
  }

  Future<void> _revert(FestivalModel festival, PublishState state) async {
    final bool confirmed =
        await confirmRevert(context, title: festival.title, state: state);
    if (!confirmed || !mounted) return;

    final bool done = await ref.read(adminSaveProvider.notifier).removeOverride(
          collection: FirestorePaths.festivals,
          documentId: festival.id,
          state: state,
          summary: festival.title,
        );

    if (!mounted) return;
    if (done) {
      context.showSnack('Done.', icon: Icons.undo_rounded);
      context.go(AppRoutes.adminFestivals);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminRecord<FestivalModel>> records =
        ref.watch(adminFestivalsProvider).value ??
            const <AdminRecord<FestivalModel>>[];

    AdminRecord<FestivalModel>? existing;
    for (final AdminRecord<FestivalModel> record in records) {
      if (record.id == widget.festivalId) existing = record;
    }

    if (widget.isNew) {
      _seed(_blank);
    } else if (existing != null) {
      _seed(existing.value);
    } else if (records.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          emoji: '🔎',
          title: 'Not found',
          message: 'No festival with id "${widget.festivalId}".',
        ),
      );
    } else {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final PublishState state = existing?.state ?? PublishState.added;
    final AdminSaveState save = ref.watch(adminSaveProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New festival' : 'Edit festival'),
        actions: <Widget>[
          if (!widget.isNew && state.isOverridden && existing != null)
            IconButton(
              tooltip: state == PublishState.added ? 'Delete' : 'Revert to bundled',
              icon: Icon(
                state == PublishState.added
                    ? Icons.delete_outline_rounded
                    : Icons.undo_rounded,
              ),
              onPressed: () => _revert(existing!.value, state),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.lg,
          AppSpacing.pageH,
          AppSpacing.huge,
        ),
        children: <Widget>[
          if (!widget.isNew) PublishBadge(state),

          // Dates come first. Everything else about a festival is stable prose;
          // the table is the part that expires, and it is why an admin opens
          // this screen.
          const AdminSection(
            'Dates',
            subtitle: 'One row per year, checked against a published panchang. '
                'The app never computes these.',
          ),
          _DateTable(
            dates: _dates,
            onAdd: _addYear,
            onEdit: _editYear,
            onRemove: _removeYear,
          ),
          if (_issues.forField('dates') != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ValidationSummary(
              _issues
                  .where((ValidationIssue i) => i.field == 'dates')
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Lunar rule',
            controller: _field('lunarRule'),
            hint: 'Phalguna · Krishna Chaturdashi',
            error: _issues.forField('lunarRule'),
            helper: 'Shown instead of a countdown once the table runs out. It is '
                'what a reader takes to their own panchang.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Duration (days)',
            controller: _field('durationDays'),
            keyboardType: TextInputType.number,
            error: _issues.forField('durationDays'),
            helper: 'Navratri is 9, Diwali 5, most are 1. Counted inclusive of '
                'the start, so the festival stays current on its last day.',
          ),

          const AdminSection('Identity'),
          AdminField(
            label: 'Id',
            controller: _field('id'),
            enabled: widget.isNew,
            error: _issues.forField('id'),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 96,
                child: AdminField(
                  label: 'Emoji',
                  controller: _field('emoji'),
                  error: _issues.forField('emoji'),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: AdminField(
                  label: 'Title',
                  controller: _field('title'),
                  error: _issues.forField('title'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Devanagari name',
            controller: _field('sanskritTitle'),
            hint: 'महाशिवरात्रि',
            error: _issues.forField('sanskritTitle'),
            helper: 'Searched alongside the English name, so a reader typing in '
                'their own script finds it.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Subtitle',
            controller: _field('subtitle'),
            error: _issues.forField('subtitle'),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Description',
            controller: _field('description'),
            maxLines: 5,
            error: _issues.forField('description'),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Greeting',
            controller: _field('greeting'),
            hint: 'शुभ दीपावली',
            helper: 'Shown in Devanagari on the detail header.',
          ),

          const AdminSection('Observances'),
          _ObservanceEditor(observances: _observances),

          const AdminSection('Reading list'),
          AdminListField(
            label: 'Content ids',
            controller: _field('contentIds'),
            error: _issues.forField('contentIds'),
            helper: 'In reading order. Ids that do not resolve are skipped '
                'rather than shown broken.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Order',
            controller: _field('order'),
            keyboardType: TextInputType.number,
            helper: 'Position in the all-festivals listing, roughly '
                'chronological. The upcoming rail sorts by real date instead.',
          ),

          const SizedBox(height: AppSpacing.xxl),
          ValidationSummary(_issues),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: save.isSaving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: save.isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_rounded),
            label: Text(save.isSaving ? 'Publishing…' : 'Publish'),
          ),
        ],
      ),
    );
  }

  static const FestivalModel _blank = FestivalModel(
    id: '',
    title: '',
    sanskritTitle: '',
    subtitle: '',
    description: '',
    emoji: '🪔',
    order: 0,
    lunarRule: '',
    dates: <int, DateTime>{},
  );
}

// ---------------------------------------------------------------------------
// The date table
// ---------------------------------------------------------------------------

/// One row per year, with the year-on-year drift shown beside each.
///
/// The drift column is the whole point. A list of dates tells you nothing about
/// whether they are right; a list that says "−11 days" beside each one makes a
/// transposed digit jump out as "+218 days" without anybody having to check
/// anything.
class _DateTable extends StatelessWidget {
  const _DateTable({
    required this.dates,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
  });

  final Map<int, DateTime> dates;
  final VoidCallback onAdd;
  final void Function(int year) onEdit;
  final void Function(int year) onRemove;

  @override
  Widget build(BuildContext context) {
    final List<int> years = dates.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (years.isEmpty)
          const AdminNotice(
            icon: Icons.event_busy_rounded,
            message:
                'No dates yet. The festival will appear with its description '
                'and lunar rule, and no countdown.',
          ),
        for (int i = 0; i < years.length; i++)
          _DateRow(
            year: years[i],
            date: dates[years[i]]!,
            previous: i == 0 ? null : dates[years[i - 1]],
            onEdit: () => onEdit(years[i]),
            onRemove: () => onRemove(years[i]),
          ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(
            years.isEmpty
                ? 'Add a year'
                : 'Add ${years.last + 1}',
          ),
        ),
      ],
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.year,
    required this.date,
    required this.previous,
    required this.onEdit,
    required this.onRemove,
  });

  final int year;
  final DateTime date;
  final DateTime? previous;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final int? drift = previous == null
        ? null
        : FestivalValidator.yearOnYearDrift(previous!, date);
    final bool implausible =
        drift != null && drift.abs() > FestivalValidator.maxYearOnYearDriftDays;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: context.colors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: implausible
                  ? context.colors.error
                  : context.colors.outline,
            ),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 52,
                child: Text('$year', style: context.text.titleSmall),
              ),
              Expanded(
                child: Text(
                  Formatters.festivalDate(date, now: DateTime(year)),
                  style: context.text.bodyLarge,
                ),
              ),
              if (drift != null)
                Text(
                  '${drift > 0 ? '+' : ''}$drift d',
                  style: context.text.labelSmall?.copyWith(
                    color: implausible ? context.colors.error : null,
                    fontWeight: implausible ? FontWeight.w700 : null,
                  ),
                ),
              IconButton(
                tooltip: 'Remove $year',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Observances
// ---------------------------------------------------------------------------

/// Title/description pairs, added and removed in place.
///
/// Mutates the list it is handed rather than handing a new one back on every
/// keystroke. That list *is* the editor's `_observances`, so it is always
/// current at save time without the parent rebuilding — and the parent
/// rebuilding per character would rebuild every field on a long form for no
/// visible gain.
class _ObservanceEditor extends StatefulWidget {
  const _ObservanceEditor({required this.observances});

  final List<FestivalObservance> observances;

  @override
  State<_ObservanceEditor> createState() => _ObservanceEditorState();
}

class _ObservanceEditorState extends State<_ObservanceEditor> {
  final List<TextEditingController> _titles = <TextEditingController>[];
  final List<TextEditingController> _descriptions = <TextEditingController>[];

  @override
  void initState() {
    super.initState();
    for (final FestivalObservance observance in widget.observances) {
      _titles.add(TextEditingController(text: observance.title));
      _descriptions.add(TextEditingController(text: observance.description));
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      ..._titles,
      ..._descriptions,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Writes the controllers back into the model list the editor will save.
  void _sync() {
    widget.observances
      ..clear()
      ..addAll(<FestivalObservance>[
        for (int i = 0; i < _titles.length; i++)
          FestivalObservance(
            title: _titles[i].text.trim(),
            description: _descriptions[i].text.trim(),
          ),
      ]);
  }

  void _add() {
    setState(() {
      _titles.add(TextEditingController());
      _descriptions.add(TextEditingController());
    });
    _sync();
  }

  void _remove(int index) {
    setState(() {
      _titles.removeAt(index).dispose();
      _descriptions.removeAt(index).dispose();
    });
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < _titles.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: AppCard(
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AdminField(
                          label: 'Observance ${i + 1}',
                          controller: _titles[i],
                          onChanged: (_) => _sync(),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => _remove(i),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AdminField(
                    label: 'What to do',
                    controller: _descriptions[i],
                    maxLines: 3,
                    onChanged: (_) => _sync(),
                  ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add an observance'),
        ),
      ],
    );
  }
}
