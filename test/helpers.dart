import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:essence_pro/data/database.dart';

AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}
