import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart';

import '../focilo_models.dart';
import 'focilo_database.dart';

class FociloRepository {
  FociloRepository(this.db);

  final FociloDatabase db;

  static Future<FociloRepository> open() async {
    final repository = FociloRepository(FociloDatabase.open());
    await repository._seedIfNeeded();
    return repository;
  }

  static Future<FociloRepository> openInMemory() async {
    final repository = FociloRepository(FociloDatabase.inMemory());
    await repository._seedIfNeeded();
    return repository;
  }

  Future<void> close() => db.close();

  Future<FociloDashboard> loadDashboard() async {
    final bucketRows = await (db.select(
      db.taskBuckets,
    )..orderBy([(row) => OrderingTerm(expression: row.position)])).get();
    final taskRows = await (db.select(
      db.tasks,
    )..orderBy([(row) => OrderingTerm(expression: row.priority)])).get();
    final sessionRows =
        await (db.select(db.focusSessions)..orderBy([
              (row) => OrderingTerm(
                expression: row.recordedAt,
                mode: OrderingMode.desc,
              ),
            ]))
            .get();

    return FociloDashboard(
      buckets: bucketRows
          .map(
            (row) => TaskBucket(
              id: row.id,
              kind: row.kind,
              name: row.name,
              accent: Color(row.accentArgb),
              note: row.note,
              position: row.position,
            ),
          )
          .toList(growable: false),
      tasks: taskRows
          .map(
            (row) => FociloTask(
              id: row.id,
              bucketId: row.bucketId,
              title: row.title,
              notes: row.notes,
              status: taskStatusFromDbValue(row.status),
              progressPercent: row.progressPercent,
              priority: row.priority,
              estimateMinutes: row.estimateMinutes,
              dueAt: row.dueAt,
              completedAt: row.completedAt,
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
            ),
          )
          .toList(growable: false),
      sessions: sessionRows
          .map(
            (row) => FocusSession(
              id: row.id,
              taskId: row.taskId,
              minutes: row.minutes,
              recordedAt: row.recordedAt,
            ),
          )
          .toList(growable: false),
    );
  }

  Future<void> addTask({
    required int bucketId,
    required String title,
    String? notes,
    int? estimateMinutes,
    DateTime? dueAt,
  }) async {
    final bucket = await _bucketById(bucketId);
    final taskRows =
        await (db.select(db.tasks)
              ..where((row) => row.bucketId.equals(bucketId))
              ..orderBy([(row) => OrderingTerm(expression: row.priority)]))
            .get();
    final nextPriority = taskRows.isEmpty
        ? 1
        : taskRows.map((row) => row.priority).reduce(max) + 1;
    final now = DateTime.now();
    final normalizedTitle = title.trim();
    final normalizedNotes = notes?.trim();

    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            bucketId: bucketId,
            title: normalizedTitle,
            notes: normalizedNotes == null || normalizedNotes.isEmpty
                ? const Value.absent()
                : Value(normalizedNotes),
            status: _defaultStatusForBucket(bucket.kind).dbValue,
            progressPercent: _defaultProgressForBucket(bucket.kind),
            priority: nextPriority,
            estimateMinutes: estimateMinutes == null
                ? const Value.absent()
                : Value(estimateMinutes),
            dueAt: dueAt == null ? const Value.absent() : Value(dueAt),
            completedAt: const Value.absent(),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> updateTaskProgress(int taskId, int progressPercent) async {
    final normalized = progressPercent.clamp(0, 100);
    final status = _statusForProgress(normalized);
    final bucketId = await _bucketIdForStatus(status);
    final now = DateTime.now();

    await (db.update(db.tasks)..where((row) => row.id.equals(taskId))).write(
      TasksCompanion(
        bucketId: Value(bucketId),
        status: Value(status.dbValue),
        progressPercent: Value(normalized),
        completedAt: Value(status == TaskStatus.done ? now : null),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteTask(int taskId) async {
    await (db.delete(db.tasks)..where((row) => row.id.equals(taskId))).go();
  }

  Future<void> recordFocusSession(int minutes, {int? taskId}) async {
    if (minutes <= 0) return;
    await db
        .into(db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            taskId: taskId == null ? const Value.absent() : Value(taskId),
            minutes: minutes,
            recordedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _seedIfNeeded() async {
    final existing = await db.select(db.taskBuckets).get();
    if (existing.isNotEmpty) return;

    await db.transaction(() async {
      final now = DateTime.now();
      final inboxId = await db
          .into(db.taskBuckets)
          .insert(
            TaskBucketsCompanion.insert(
              kind: 'inbox',
              name: 'Inbox',
              accentArgb: const Color(0xFF1D4ED8).toARGB32(),
              note: 'Capture fresh work and triage it quickly.',
              position: 1,
            ),
          );
      final focusId = await db
          .into(db.taskBuckets)
          .insert(
            TaskBucketsCompanion.insert(
              kind: 'focus',
              name: 'Focus',
              accentArgb: const Color(0xFFF59E0B).toARGB32(),
              note: 'Active work that should move today.',
              position: 2,
            ),
          );
      final shippedId = await db
          .into(db.taskBuckets)
          .insert(
            TaskBucketsCompanion.insert(
              kind: 'shipped',
              name: 'Shipped',
              accentArgb: const Color(0xFF059669).toARGB32(),
              note: 'Completed work and closed items.',
              position: 3,
            ),
          );

      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              bucketId: inboxId,
              title: 'Review onboarding copy',
              notes: const Value(
                'Tighten the mobile-first welcome flow before release.',
              ),
              status: TaskStatus.todo.dbValue,
              progressPercent: 0,
              priority: 1,
              estimateMinutes: const Value(25),
              dueAt: Value(now.add(const Duration(hours: 4))),
              completedAt: const Value.absent(),
              createdAt: now.subtract(const Duration(days: 1)),
              updatedAt: now.subtract(const Duration(days: 1)),
            ),
          );

      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              bucketId: focusId,
              title: 'Refine dashboard spacing',
              notes: const Value(
                'Use the current board as a guide for the mobile rewrite.',
              ),
              status: TaskStatus.inProgress.dbValue,
              progressPercent: 55,
              priority: 2,
              estimateMinutes: const Value(40),
              dueAt: Value(now),
              completedAt: const Value.absent(),
              createdAt: now.subtract(const Duration(hours: 6)),
              updatedAt: now.subtract(const Duration(minutes: 45)),
            ),
          );

      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(
              bucketId: shippedId,
              title: 'Ship initial mobile shell',
              notes: const Value(
                'Flutter app scaffolded and branded as Focilo.',
              ),
              status: TaskStatus.done.dbValue,
              progressPercent: 100,
              priority: 3,
              estimateMinutes: const Value(60),
              dueAt: const Value.absent(),
              completedAt: Value(now.subtract(const Duration(hours: 2))),
              createdAt: now.subtract(const Duration(days: 2)),
              updatedAt: now.subtract(const Duration(hours: 2)),
            ),
          );
    });
  }

  Future<DbTaskBucket> _bucketById(int bucketId) async {
    return (db.select(
      db.taskBuckets,
    )..where((row) => row.id.equals(bucketId))).getSingle();
  }

  Future<int> _bucketIdForKind(String kind) async {
    final bucket = await (db.select(
      db.taskBuckets,
    )..where((row) => row.kind.equals(kind))).getSingle();
    return bucket.id;
  }

  Future<int> _bucketIdForStatus(TaskStatus status) async {
    return switch (status) {
      TaskStatus.todo => _bucketIdForKind('inbox'),
      TaskStatus.inProgress => _bucketIdForKind('focus'),
      TaskStatus.done => _bucketIdForKind('shipped'),
    };
  }

  TaskStatus _statusForProgress(int progressPercent) {
    if (progressPercent <= 0) return TaskStatus.todo;
    if (progressPercent >= 100) return TaskStatus.done;
    return TaskStatus.inProgress;
  }

  TaskStatus _defaultStatusForBucket(String kind) {
    return switch (kind) {
      'focus' => TaskStatus.inProgress,
      'shipped' => TaskStatus.done,
      _ => TaskStatus.todo,
    };
  }

  int _defaultProgressForBucket(String kind) {
    return switch (kind) {
      'focus' => 50,
      'shipped' => 100,
      _ => 0,
    };
  }
}
