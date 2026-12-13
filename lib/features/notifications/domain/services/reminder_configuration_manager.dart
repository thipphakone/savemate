import 'dart:developer' as developer;

import '../entities/reminder_configuration.dart';
import '../repositories/reminder_configuration_repository.dart';
import 'notification_lifecycle_synchronizer.dart';
import 'notification_permission_manager.dart';

class ReminderConfigurationManager {
  const ReminderConfigurationManager({
    required this._repository,
    required this._permissionManager,
    required this._synchronizer,
  });

  final ReminderConfigurationRepository _repository;
  final NotificationPermissionManager _permissionManager;
  final NotificationLifecycleSynchronizer _synchronizer;

  Future<NotificationPermissionStatus?> save(
    ReminderConfiguration configuration,
  ) async {
    final previous = await _repository.getByPlanId(configuration.planId);
    await _repository.save(configuration);
    final firstEnable = configuration.enabled && previous?.enabled != true;
    final permission = await _permissionAfterSave(
      enabled: configuration.enabled,
      request: firstEnable,
    );
    await _reconcile(configuration.planId);
    return permission;
  }

  Future<NotificationPermissionStatus?> setEnabled(
    String planId,
    bool enabled,
  ) async {
    final previous = await _repository.getByPlanId(planId);
    await _repository.setEnabled(planId, enabled);
    final permission = await _permissionAfterSave(
      enabled: enabled,
      request: enabled && previous != null && !previous.enabled,
    );
    await _reconcile(planId);
    return permission;
  }

  Future<void> deleteByPlanId(String planId) async {
    await _repository.deleteByPlanId(planId);
    await _reconcile(planId);
  }

  Future<NotificationPermissionStatus?> _permissionAfterSave({
    required bool enabled,
    required bool request,
  }) async {
    if (!enabled) return null;
    try {
      return request
          ? await _permissionManager.requestPermission()
          : await _permissionManager.permissionStatus();
    } catch (error, stackTrace) {
      developer.log(
        'Reminder configuration was saved, but permission status could not be read.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return NotificationPermissionStatus.unknown;
    }
  }

  Future<void> _reconcile(String planId) async {
    try {
      final result = await _synchronizer.reconcilePlan(planId);
      if (!result.succeeded) {
        developer.log(
          'Reminder configuration was saved, but its notification schedule needs reconciliation.',
          name: 'savemate.notifications',
          error: result.error ?? result.reconciliation,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Reminder configuration was saved, but notification reconciliation failed.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
