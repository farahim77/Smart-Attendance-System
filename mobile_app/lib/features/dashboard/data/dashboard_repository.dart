import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../../../models/dashboard.dart';
import 'mock_dashboard_repository.dart';

abstract interface class DashboardRepository {
  Future<StudentDashboard> student();
  Future<FacultyDashboard> faculty();
  Future<AdminDashboard> admin();
}

/// Real backend. Endpoints are documented in docs/API_DOCUMENTATION.md
/// and implemented in Phase 3–4.
class ApiDashboardRepository implements DashboardRepository {
  ApiDashboardRepository(this._api);

  final ApiClient _api;

  @override
  Future<StudentDashboard> student() async => StudentDashboard.fromJson(
      await _api.get('/student/dashboard') as Map<String, dynamic>);

  @override
  Future<FacultyDashboard> faculty() async => FacultyDashboard.fromJson(
      await _api.get('/faculty/dashboard') as Map<String, dynamic>);

  @override
  Future<AdminDashboard> admin() async => AdminDashboard.fromJson(
      await _api.get('/admin/dashboard') as Map<String, dynamic>);
}

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => AppConfig.useMockApi
      ? MockDashboardRepository()
      : ApiDashboardRepository(ref.watch(apiClientProvider)),
);

final studentDashboardProvider = FutureProvider.autoDispose<StudentDashboard>(
  (ref) => ref.watch(dashboardRepositoryProvider).student(),
);

final facultyDashboardProvider = FutureProvider.autoDispose<FacultyDashboard>(
  (ref) => ref.watch(dashboardRepositoryProvider).faculty(),
);

final adminDashboardProvider = FutureProvider.autoDispose<AdminDashboard>(
  (ref) => ref.watch(dashboardRepositoryProvider).admin(),
);
