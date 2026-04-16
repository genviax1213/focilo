import 'dart:async';

import 'package:flutter/material.dart';

import 'focilo_models.dart';
import 'focilo_store.dart';

class FociloHomeShell extends StatefulWidget {
  const FociloHomeShell({super.key, required this.store});

  final FociloStore store;

  @override
  State<FociloHomeShell> createState() => _FociloHomeShellState();
}

class _FociloHomeShellState extends State<FociloHomeShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        return Scaffold(
          body: SafeArea(
            child: IndexedStack(
              index: _currentIndex,
              children: <Widget>[
                BoardScreen(
                  store: widget.store,
                  onAddTask: (bucketId) {
                    unawaited(_openComposer(context, bucketId));
                  },
                ),
                FocusScreen(store: widget.store),
              ],
            ),
          ),
          floatingActionButton: _currentIndex == 0
              ? FloatingActionButton.extended(
                  onPressed: () => _openComposer(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Task'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (value) =>
                setState(() => _currentIndex = value),
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.view_agenda_rounded),
                label: 'Board',
              ),
              NavigationDestination(
                icon: Icon(Icons.timer_rounded),
                label: 'Focus',
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openComposer(BuildContext context, [int? bucketId]) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) =>
          TaskComposerSheet(store: widget.store, initialBucketId: bucketId),
    );
  }
}

class BoardScreen extends StatelessWidget {
  const BoardScreen({super.key, required this.store, required this.onAddTask});

  final FociloStore store;
  final ValueChanged<int?> onAddTask;

  @override
  Widget build(BuildContext context) {
    final buckets = store.buckets;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: <Widget>[
        _HeroCard(store: store, onAddTask: () => onAddTask(null)),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: MediaQuery.sizeOf(context).width > 700 ? 1.9 : 1.25,
          children: <Widget>[
            _MetricCard(
              label: 'Tasks',
              value: store.totalTasks.toString(),
              icon: Icons.format_list_bulleted_rounded,
              tint: const Color(0xFF1D4ED8),
            ),
            _MetricCard(
              label: 'Done',
              value: store.doneTasks.toString(),
              icon: Icons.check_circle_rounded,
              tint: const Color(0xFF059669),
            ),
            _MetricCard(
              label: 'Due today',
              value: store.dueToday.toString(),
              icon: Icons.event_rounded,
              tint: const Color(0xFFF59E0B),
            ),
            _MetricCard(
              label: 'Focus min',
              value: store.focusMinutesToday.toString(),
              icon: Icons.local_fire_department_rounded,
              tint: const Color(0xFF0F4C5C),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...buckets.map((bucket) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TaskBucketSection(
              store: store,
              bucket: bucket,
              onAddTask: onAddTask,
            ),
          );
        }),
      ],
    );
  }
}

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.store});

  final FociloStore store;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  int? _selectedTaskId;

  @override
  void initState() {
    super.initState();
    final tasks = widget.store.activeFocusTasks.isNotEmpty
        ? widget.store.activeFocusTasks
        : widget.store.allTasks;
    _selectedTaskId = tasks.isNotEmpty ? tasks.first.id : null;
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.store.activeFocusTasks.isNotEmpty
        ? widget.store.activeFocusTasks
        : widget.store.allTasks;
    final selectedTaskId =
        _selectedTaskId != null &&
            tasks.any((task) => task.id == _selectedTaskId)
        ? _selectedTaskId
        : tasks.isNotEmpty
        ? tasks.first.id
        : null;
    final activeTask = selectedTaskId == null
        ? null
        : tasks.firstWhere((task) => task.id == selectedTaskId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: <Widget>[
        const _SectionTitle(
          title: 'Focus mode',
          subtitle:
              'Track a deliberate block, then record the session against the app.',
        ),
        const SizedBox(height: 16),
        FocusTimerCard(
          store: widget.store,
          activeTask: activeTask,
          onTaskChanged: (taskId) => setState(() => _selectedTaskId = taskId),
          tasks: tasks,
        ),
        const SizedBox(height: 16),
        _RecentSessions(store: widget.store),
      ],
    );
  }
}

class FocusTimerCard extends StatefulWidget {
  const FocusTimerCard({
    super.key,
    required this.store,
    required this.activeTask,
    required this.tasks,
    required this.onTaskChanged,
  });

  final FociloStore store;
  final FociloTask? activeTask;
  final List<FociloTask> tasks;
  final ValueChanged<int> onTaskChanged;

  @override
  State<FocusTimerCard> createState() => _FocusTimerCardState();
}

class _FocusTimerCardState extends State<FocusTimerCard> {
  static const int _sessionMinutes = 25;

  Timer? _timer;
  int _remainingSeconds = _sessionMinutes * 60;
  bool _running = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    if (_running) return;
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _running = false;
          _remainingSeconds = 0;
        });
        unawaited(
          widget.store.recordFocusSession(
            _sessionMinutes,
            taskId: widget.activeTask?.id,
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Focus session recorded.')),
        );
        return;
      }
      setState(() => _remainingSeconds -= 1);
    });
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _running = false);
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _remainingSeconds = _sessionMinutes * 60;
    });
  }

  void _complete() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _remainingSeconds = _sessionMinutes * 60;
    });
    unawaited(
      widget.store.recordFocusSession(
        _sessionMinutes,
        taskId: widget.activeTask?.id,
      ),
    );
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Focus session recorded.')));
  }

  @override
  Widget build(BuildContext context) {
    final minutes = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remainingSeconds % 60).toString().padLeft(2, '0');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _SectionTitle(
              title: 'Pomodoro',
              subtitle: 'A lightweight timer with direct session logging.',
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: <Color>[Color(0xFF0F4C5C), Color(0xFF123B5D)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: <Widget>[
                  Text(
                    '$minutes:$seconds',
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.activeTask?.title ?? 'No focus task selected',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.88),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (widget.tasks.isNotEmpty)
              DropdownButtonFormField<int>(
                initialValue: widget.activeTask?.id,
                decoration: const InputDecoration(
                  labelText: 'Focus task',
                  border: OutlineInputBorder(),
                ),
                items: widget.tasks
                    .map(
                      (task) => DropdownMenuItem<int>(
                        value: task.id,
                        child: Text(
                          task.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    widget.onTaskChanged(value);
                  }
                },
              )
            else
              const Text('Add a task to the Focus bucket to use the timer.'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _running ? null : _start,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start'),
                ),
                OutlinedButton.icon(
                  onPressed: _running ? _pause : null,
                  icon: const Icon(Icons.pause_rounded),
                  label: const Text('Pause'),
                ),
                OutlinedButton.icon(
                  onPressed: _reset,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reset'),
                ),
                TextButton.icon(
                  onPressed: _complete,
                  icon: const Icon(Icons.done_rounded),
                  label: const Text('Record'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TaskBucketSection extends StatelessWidget {
  const TaskBucketSection({
    super.key,
    required this.store,
    required this.bucket,
    required this.onAddTask,
  });

  final FociloStore store;
  final TaskBucket bucket;
  final ValueChanged<int?> onAddTask;

  @override
  Widget build(BuildContext context) {
    final tasks = store.tasksForBucket(bucket.id);
    final canAdd = bucket.kind != 'shipped';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: bucket.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    bucket.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (canAdd)
                  TextButton.icon(
                    onPressed: () => onAddTask(bucket.id),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              bucket.note,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (tasks.isEmpty)
              _EmptyBucket(
                accent: bucket.accent,
                title: 'Nothing here yet',
                subtitle:
                    'Use Add to drop a task into ${bucket.name.toLowerCase()}.',
              )
            else
              Column(
                children: tasks
                    .map(
                      (task) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TaskCard(
                          store: store,
                          task: task,
                          bucketAccent: bucket.accent,
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.store,
    required this.task,
    required this.bucketAccent,
  });

  final FociloStore store;
  final FociloTask task;
  final Color bucketAccent;

  Future<void> _confirmDelete(BuildContext context) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('This will permanently remove "${task.title}".'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      unawaited(store.deleteTask(task.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = task.progressPercent / 100;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: bucketAccent.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      task.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (task.notes != null &&
                        task.notes!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        task.notes!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _confirmDelete(context),
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: 'Delete task',
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: progress,
              backgroundColor: bucketAccent.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(bucketAccent),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _StatusChip(label: task.status.label, color: bucketAccent),
              if (task.estimateMinutes != null)
                _StatusChip(
                  label: '${task.estimateMinutes} min',
                  color: const Color(0xFF475569),
                ),
              if (task.dueAt != null)
                _StatusChip(
                  label: 'Due ${store.formatDate(task.dueAt!)}',
                  color: const Color(0xFFB45309),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton(
                onPressed: () =>
                    unawaited(store.updateTaskProgress(task.id, 25)),
                child: const Text('25%'),
              ),
              OutlinedButton(
                onPressed: () =>
                    unawaited(store.updateTaskProgress(task.id, 60)),
                child: const Text('60%'),
              ),
              FilledButton(
                onPressed: () =>
                    unawaited(store.updateTaskProgress(task.id, 100)),
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TaskComposerSheet extends StatefulWidget {
  const TaskComposerSheet({
    super.key,
    required this.store,
    this.initialBucketId,
  });

  final FociloStore store;
  final int? initialBucketId;

  @override
  State<TaskComposerSheet> createState() => _TaskComposerSheetState();
}

class _TaskComposerSheetState extends State<TaskComposerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  final _estimateController = TextEditingController(text: '25');
  int _bucketId = 1;
  DateTime? _dueAt;

  List<TaskBucket> get _creationBuckets => widget.store.buckets
      .where((bucket) => bucket.kind != 'shipped')
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final creationBuckets = _creationBuckets;
    if (widget.initialBucketId != null &&
        creationBuckets.any((bucket) => bucket.id == widget.initialBucketId)) {
      _bucketId = widget.initialBucketId!;
    } else if (creationBuckets.isNotEmpty) {
      _bucketId = creationBuckets.first.id;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _estimateController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 1)),
      initialDate: _dueAt ?? now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (!context.mounted) return;
    if (picked != null) {
      setState(() => _dueAt = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final creationBuckets = _creationBuckets;
    final bucketValue = creationBuckets.any((bucket) => bucket.id == _bucketId)
        ? _bucketId
        : null;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'New task',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Task title',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a title';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            if (creationBuckets.isEmpty)
              const Text('No writable buckets are available right now.')
            else
              DropdownButtonFormField<int>(
                initialValue: bucketValue,
                decoration: const InputDecoration(
                  labelText: 'Bucket',
                  border: OutlineInputBorder(),
                ),
                items: creationBuckets
                    .map(
                      (bucket) => DropdownMenuItem<int>(
                        value: bucket.id,
                        child: Text(bucket.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _bucketId = value);
                  }
                },
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _estimateController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Estimate minutes',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDueDate,
              icon: const Icon(Icons.event_rounded),
              label: Text(
                _dueAt == null
                    ? 'Pick due date'
                    : 'Due ${widget.store.formatDate(_dueAt!)}',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (!(_formKey.currentState?.validate() ?? false)) return;
                  final navigator = Navigator.of(context);
                  await widget.store.addTask(
                    bucketId: _bucketId,
                    title: _titleController.text,
                    notes: _notesController.text,
                    estimateMinutes: int.tryParse(_estimateController.text),
                    dueAt: _dueAt,
                  );
                  if (!mounted) return;
                  navigator.pop();
                },
                child: const Text('Create task'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.store, required this.onAddTask});

  final FociloStore store;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF0F4C5C), Color(0xFF153E75)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Focilo',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'A mobile task board with focus tracking and quick session logging.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.tonalIcon(
                onPressed: onAddTask,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add task'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                onPressed: () {},
                icon: const Icon(Icons.timeline_rounded),
                label: const Text('View progress'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: store.completionRate,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            minHeight: 10,
          ),
          const SizedBox(height: 8),
          Text(
            '${(store.completionRate * 100).round()}% of current tasks completed',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tint.withValues(alpha: 0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: tint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EmptyBucket extends StatelessWidget {
  const _EmptyBucket({
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label),
      labelStyle: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(color: color),
      backgroundColor: color.withValues(alpha: 0.1),
      side: BorderSide(color: color.withValues(alpha: 0.2)),
    );
  }
}

class _RecentSessions extends StatelessWidget {
  const _RecentSessions({required this.store});

  final FociloStore store;

  @override
  Widget build(BuildContext context) {
    final sessions = store.sessions.take(4).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _SectionTitle(
              title: 'Recent sessions',
              subtitle: 'Focus minutes roll up into a daily activity log.',
            ),
            const SizedBox(height: 16),
            if (sessions.isEmpty)
              const _EmptyBucket(
                accent: Color(0xFF0F4C5C),
                title: 'No sessions yet',
                subtitle: 'Record your first focus block to see it here.',
              )
            else
              Column(
                children: sessions
                    .map(
                      (session) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.timer_rounded),
                        title: Text('${session.minutes} minute block'),
                        subtitle: Text(
                          '${session.recordedAt.month}/${session.recordedAt.day} at '
                          '${session.recordedAt.hour.toString().padLeft(2, '0')}:'
                          '${session.recordedAt.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}
