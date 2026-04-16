import 'dart:async';

import 'package:flutter/material.dart';

import 'data/focilo_repository.dart';
import 'focilo_models.dart';

class FociloStore extends ChangeNotifier {
  FociloStore._(this._repository);

  final FociloRepository _repository;
  FociloDashboard _dashboard = const FociloDashboard.empty();
  bool _isLoading = false;
  String? _error;

  static Future<FociloStore> create() async {
    final repository = await FociloRepository.open();
    final store = FociloStore._(repository);
    await store.reload(propagateError: true);
    return store;
  }

  static Future<FociloStore> createInMemory() async {
    final repository = await FociloRepository.openInMemory();
    final store = FociloStore._(repository);
    await store.reload(propagateError: true);
    return store;
  }

  bool get isLoading => _isLoading;

  String? get errorMessage => _error;

  List<TaskBucket> get buckets => List.unmodifiable(_dashboard.buckets);

  List<FociloTask> get allTasks => List.unmodifiable(_dashboard.tasks);

  List<FociloTask> tasksForBucket(int bucketId) =>
      _dashboard.tasksForBucket(bucketId);

  List<FociloTask> get activeFocusTasks => _dashboard.activeFocusTasks;

  List<FocusSession> get sessions => List.unmodifiable(_dashboard.sessions);

  int get totalTasks => _dashboard.totalTasks;

  int get doneTasks => _dashboard.doneTasks;

  int get dueToday => _dashboard.dueToday;

  int get focusMinutesToday => _dashboard.focusMinutesToday;

  double get completionRate => _dashboard.completionRate;

  String formatDate(DateTime dateTime) => _dashboard.formatDate(dateTime);

  Future<void> reload({bool propagateError = false}) async {
    _isLoading = true;
    notifyListeners();
    try {
      _dashboard = await _repository.loadDashboard();
      _error = null;
    } catch (_) {
      _error = 'Could not load dashboard.';
      if (propagateError) {
        rethrow;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addTask({
    required int bucketId,
    required String title,
    String? notes,
    int? estimateMinutes,
    DateTime? dueAt,
  }) async {
    try {
      await _repository.addTask(
        bucketId: bucketId,
        title: title,
        notes: notes,
        estimateMinutes: estimateMinutes,
        dueAt: dueAt,
      );
      await reload();
    } catch (_) {
      _error = 'Could not create task.';
      notifyListeners();
    }
  }

  Future<void> updateTaskProgress(int taskId, int progressPercent) async {
    try {
      await _repository.updateTaskProgress(taskId, progressPercent);
      await reload();
    } catch (_) {
      _error = 'Could not update progress.';
      notifyListeners();
    }
  }

  Future<void> deleteTask(int taskId) async {
    try {
      await _repository.deleteTask(taskId);
      await reload();
    } catch (_) {
      _error = 'Could not delete task.';
      notifyListeners();
    }
  }

  Future<void> recordFocusSession(int minutes, {int? taskId}) async {
    try {
      await _repository.recordFocusSession(minutes, taskId: taskId);
      await reload();
    } catch (_) {
      _error = 'Could not record focus session.';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_repository.close());
    super.dispose();
  }
}
