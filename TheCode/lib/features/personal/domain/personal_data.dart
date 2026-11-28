class PersonalHabit {
  const PersonalHabit({
    required this.title,
    required this.detail,
    required this.streakDays,
    this.isCompleted = false,
  });
  final String title, detail;
  final int streakDays;
  final bool isCompleted;
}

class PersonalPlanBlock {
  const PersonalPlanBlock(this.time, this.title, this.detail);
  final String time, title, detail;
}

class PersonalData {
  const PersonalData({
    this.dayLabel = 'Today',
    this.focusMinutes = 0,
    this.focusGoalMinutes = 60,
    this.habits = const [],
    this.plan = const [],
  });
  final String dayLabel;
  final int focusMinutes, focusGoalMinutes;
  final List<PersonalHabit> habits;
  final List<PersonalPlanBlock> plan;

  int get completedHabits => habits.where((habit) => habit.isCompleted).length;
  double get focusProgress => focusGoalMinutes <= 0
      ? 0
      : (focusMinutes / focusGoalMinutes).clamp(0.0, 1.0);
}

/// A fixed, fictional day keeps the Phase 1 preview reproducible.
const samplePersonal = PersonalData(
  dayLabel: 'Saturday, 28 November · Sample day',
  focusMinutes: 25,
  focusGoalMinutes: 60,
  habits: [
    PersonalHabit(
      title: 'Morning walk',
      detail: '20 minutes outdoors',
      streakDays: 5,
      isCompleted: true,
    ),
    PersonalHabit(
      title: 'Drink water',
      detail: '6 of 8 glasses',
      streakDays: 3,
    ),
    PersonalHabit(
      title: 'Read a little',
      detail: '10 pages before breakfast',
      streakDays: 7,
      isCompleted: true,
    ),
  ],
  plan: [
    PersonalPlanBlock(
      '09:00–09:25',
      'Weekly budget review',
      'Completed · A quiet start with your spending tracker.',
    ),
    PersonalPlanBlock(
      '11:30–12:00',
      'Pick up groceries',
      'Errands · Vegetables, oats, yogurt and coffee.',
    ),
    PersonalPlanBlock(
      '15:00–15:35',
      'Plan meals for the week',
      'Focus block · 35 minutes to reach your daily focus goal.',
    ),
    PersonalPlanBlock(
      '19:00–19:30',
      'Call family',
      'Personal time · Catch up after dinner.',
    ),
  ],
);
