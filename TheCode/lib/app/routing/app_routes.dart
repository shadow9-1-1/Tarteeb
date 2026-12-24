import '../../features/campus/domain/timetable.dart';
import '../../features/shared/search/domain/content_query.dart';
import '../../features/shared/summary/domain/productivity_summary.dart';
import '../../features/shared/tasks/domain/task_mode.dart';

abstract final class AppRoutes {
  static const launch = 'launch';
  static const onboarding = 'onboarding';
  static const signIn = 'signIn';
  static const register = 'register';
  static const resetPassword = 'resetPassword';
  static const privacy = 'privacy';
  static const chooseMode = 'chooseMode';
  static const campusPreview = 'campusPreview';
  static const personalPreview = 'personalPreview';
  static const campus = 'campus';
  static const personal = 'personal';
  static const personalTasks = 'personal-tasks';
  static const personalPlanner = 'personal-planner';

  static const launchPath = '/launch';
  static const onboardingPath = '/onboarding';
  static const signInPath = '/sign-in';
  static const registerPath = '/register';
  static const resetPasswordPath = '/reset-password';
  static const restorePreferencesPath = '/restore-preferences';
  static const preferencesPath = '/preferences';
  static const privacyPath = '/onboarding/privacy';
  static const chooseModePath = '/onboarding/mode';
  static const campusPreviewPath = '/preview/campus';
  static const personalPreviewPath = '/preview/personal';
  static const campusPath = '/campus';
  static const personalPath = '/personal';
  static const personalTasksPath = '/personal/tasks';
  static const personalPlannerPath = '/personal/planner';

  static const publicPaths = {
    onboardingPath,
    privacyPath,
    chooseModePath,
    campusPreviewPath,
    personalPreviewPath,
    signInPath,
    registerPath,
    resetPasswordPath,
  };

  static String entry(String path, {String? from}) => Uri(
    path: path,
    queryParameters: destination(from) == null
        ? null
        : {'from': destination(from)!},
  ).toString();

  /// Preserve public entry links during asynchronous startup, without allowing
  /// arbitrary external redirects or recursively nested return locations.
  static String? publicLocation(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        !publicPaths.contains(uri.path)) {
      return null;
    }
    return entry(uri.path, from: uri.queryParameters['from']);
  }

  /// Only known, local destinations may be restored or used as a return URL.
  static String? destination(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    if (uri.path == '/campus/summary' || uri.path == '/personal/summary') {
      final mode = uri.path.startsWith('/personal')
          ? TaskMode.personal
          : TaskMode.campus;
      return SummaryRange.parse(uri.queryParameters)?.location(mode) ??
          uri.path;
    }
    if (uri.path == '/campus/search' || uri.path == '/personal/search') {
      final mode = uri.path.startsWith('/personal')
          ? TaskMode.personal
          : TaskMode.campus;
      return ContentQuery.parse(uri.queryParameters, mode).location(mode);
    }
    if (uri.path == '/campus/study-slots') {
      final course = uri.queryParameters['course'];
      return course != null &&
              RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(course)
          ? Uri(path: uri.path, queryParameters: {'course': course}).toString()
          : uri.path;
    }
    if (uri.path == '/campus/focus') {
      final study = uri.queryParameters['study'];
      return study != null && RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(study)
          ? Uri(path: uri.path, queryParameters: {'study': study}).toString()
          : uri.path;
    }
    if (uri.path == '/personal/focus' || uri.path == '/personal/notes') {
      final task = uri.queryParameters['task'];
      return task != null && RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(task)
          ? Uri(path: uri.path, queryParameters: {'task': task}).toString()
          : uri.path;
    }
    if (uri.path == '/campus/classes') {
      return timetableLocation(parseTimetableWeek(uri.queryParameters['week']));
    }
    if (uri.path == '/campus/assignments') {
      return '/campus/assignments?sort=${uri.queryParameters['sort'] == 'course' ? 'course' : 'dueDate'}';
    }
    if (uri.path == '/campus/assignments/new' ||
        RegExp(r'^/campus/courses/[A-Za-z0-9_-]{1,128}/assignments/new$')
            .hasMatch(uri.path)) {
      return uri.path;
    }
    if (!uri.path.endsWith('/new/edit') &&
        RegExp(r'^/(campus|personal)/tasks/[A-Za-z0-9_-]{1,128}(/edit)?$')
            .hasMatch(uri.path)) {
      return uri.path;
    }
    if (RegExp(
          r'^/campus/(deadlines|courses|resources|tasks|upcoming|calendar|focus|reminders|exams|gpa)$',
        ).hasMatch(uri.path) ||
        RegExp(r'^/campus/(courses|resources)/[A-Za-z0-9_-]{1,128}$')
            .hasMatch(uri.path)) {
      return uri.path;
    }
    return switch (uri.path) {
      preferencesPath => preferencesPath,
      campusPath => campusPath,
      personalPath => personalPath,
      personalTasksPath => personalTasksPath,
      personalPlannerPath => personalPlannerPath,
      '/personal/tools' => '/personal/tools',
      '/personal/goals' => '/personal/goals',
      '/personal/projects' => '/personal/projects',
      '/personal/suggested-order' => '/personal/suggested-order',
      '/personal/eisenhower' => '/personal/eisenhower',
      '/campus/task-order' => '/campus/task-order',
      '/personal/routines' => '/personal/routines',
      '/personal/habits' => '/personal/habits',
      '/personal/upcoming' => '/personal/upcoming',
      '/personal/calendar' => '/personal/calendar',
      '/personal/focus' => '/personal/focus',
      _ => null,
    };
  }
}
