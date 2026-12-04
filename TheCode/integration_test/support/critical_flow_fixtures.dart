import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

/// Fixed inputs; Firebase still assigns the real signup UID and audit times.
abstract final class CriticalFlowFixtures {
  static const email = 'critical-flow@example.test';
  static const password = 'Emulator-critical-flow-only-123!';
  static String label(TaskMode mode) =>
      mode == TaskMode.campus ? 'Campus' : 'Personal';
  static String seedId(TaskMode mode) => 'critical-seed-${mode.name}';
  static String seedTitle(TaskMode mode) => '${label(mode)} seeded task';
  static String draftTitle(TaskMode mode) => '${label(mode)} created task';
  static String editedTitle(TaskMode mode) => '${label(mode)} edited task';
  static String notes(TaskMode mode) => '${label(mode)} deterministic notes';

  static Future<void> seed(OwnerDocumentStore store) async {
    for (final mode in TaskMode.values) {
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: seedId(mode), ownerId: store.ownerId),
          mode: mode,
          title: seedTitle(mode),
          notes: 'Unchanged isolation sentinel',
        ),
      );
    }
  }
}
