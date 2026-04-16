import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'focilo_database.g.dart';

@DataClassName('DbTaskBucket')
class TaskBuckets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  IntColumn get accentArgb => integer()();
  TextColumn get note => text()();
  IntColumn get position => integer()();
}

@DataClassName('DbTaskRow')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bucketId => integer().references(TaskBuckets, #id)();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  IntColumn get status => integer()();
  IntColumn get progressPercent => integer()();
  IntColumn get priority => integer()();
  IntColumn get estimateMinutes => integer().nullable()();
  DateTimeColumn get dueAt => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('DbFocusSession')
class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get taskId => integer().nullable().references(Tasks, #id)();
  IntColumn get minutes => integer()();
  DateTimeColumn get recordedAt => dateTime()();
}

@DriftDatabase(tables: [TaskBuckets, Tasks, FocusSessions])
class FociloDatabase extends _$FociloDatabase {
  FociloDatabase(super.executor);

  factory FociloDatabase.open() =>
      FociloDatabase(driftDatabase(name: 'focilo'));

  factory FociloDatabase.inMemory() => FociloDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
  );
}
