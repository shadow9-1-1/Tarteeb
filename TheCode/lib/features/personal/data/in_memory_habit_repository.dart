import '../../shared/planning/domain/planning_document.dart';
import 'in_memory_personal_repository.dart';

class InMemoryHabitRepository
    extends InMemoryPersonalRepository<HabitDocument> {
  InMemoryHabitRepository(String ownerId) : super(ownerId, 'habit');
}
