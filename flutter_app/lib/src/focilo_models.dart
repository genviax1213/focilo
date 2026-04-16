import 'package:flutter/material.dart';

enum TaskStatus { todo, inProgress, done }

extension TaskStatusX on TaskStatus {
  int get dbValue => index;

  String get label => switch (this) {
    TaskStatus.todo => 'Todo',
    TaskStatus.inProgress => 'In progress',
    TaskStatus.done => 'Done',
  };
}

TaskStatus taskStatusFromDbValue(int value) {
  final index = value.clamp(0, TaskStatus.values.length - 1);
  return TaskStatus.values[index];
}

class TaskBucket {
  const TaskBucket({
    required this.id,
    required this.kind,
    required this.name,
    required this.accent,
    required this.note,
    required this.position,
  });

  final int id;
  final String kind;
  final String name;
  final Color accent;
  final String note;
  final int position;
}

class FociloTask {
  const FociloTask({
    required this.id,
    required this.bucketId,
    required this.title,
    required this.status,
    required this.progressPercent,
    required this.priority,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
    this.estimateMinutes,
    this.dueAt,
    this.completedAt,
  });

  final int id;
  final int bucketId;
  final String title;
  final String? notes;
  final TaskStatus status;
  final int progressPercent;
  final int priority;
  final int? estimateMinutes;
  final DateTime? dueAt;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class FocusSession {
  const FocusSession({
    required this.id,
    required this.minutes,
    required this.recordedAt,
    this.taskId,
  });

  final int id;
  final int? taskId;
  final int minutes;
  final DateTime recordedAt;
}

class FociloDashboard {
  const FociloDashboard({
    required this.buckets,
    required this.tasks,
    required this.sessions,
  });

  const FociloDashboard.empty()
    : buckets = const <TaskBucket>[],
      tasks = const <FociloTask>[],
      sessions = const <FocusSession>[];

  final List<TaskBucket> buckets;
  final List<FociloTask> tasks;
  final List<FocusSession> sessions;

  TaskBucket? bucketByKind(String kind) {
    for (final bucket in buckets) {
      if (bucket.kind == kind) {
        return bucket;
      }
    }
    return null;
  }

  int? bucketIdByKind(String kind) => bucketByKind(kind)?.id;

  List<FociloTask> tasksForBucket(int bucketId) {
    final bucketTasks = tasks
        .where((task) => task.bucketId == bucketId)
        .toList();
    bucketTasks.sort((a, b) {
      final byPriority = a.priority.compareTo(b.priority);
      if (byPriority != 0) return byPriority;
      return a.createdAt.compareTo(b.createdAt);
    });
    return bucketTasks;
  }

  List<FociloTask> get activeFocusTasks {
    final focusBucket = bucketByKind('focus');
    if (focusBucket == null) return const <FociloTask>[];
    return tasksForBucket(
      focusBucket.id,
    ).where((task) => task.status != TaskStatus.done).toList();
  }

  int get totalTasks => tasks.length;

  int get doneTasks =>
      tasks.where((task) => task.status == TaskStatus.done).length;

  int get dueToday => tasks.where((task) {
    final dueAt = task.dueAt;
    if (dueAt == null) return false;
    return DateUtils.isSameDay(dueAt, DateTime.now());
  }).length;

  int get focusMinutesToday => sessions
      .where(
        (session) => DateUtils.isSameDay(session.recordedAt, DateTime.now()),
      )
      .fold(0, (total, session) => total + session.minutes);

  double get completionRate {
    if (tasks.isEmpty) return 0;
    return doneTasks / tasks.length;
  }

  String formatDate(DateTime dateTime) {
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${dateTime.month}/${twoDigits(dateTime.day)}';
  }
}
