import '../../domain/entities/saving_plan.dart';
import '../../domain/repositories/saving_plan_repository.dart';
import '../datasources/saving_plan_local_datasource.dart';
import '../models/saving_plan_model.dart';

class SavingPlanRepositoryImpl implements SavingPlanRepository {
  final SavingPlanLocalDataSource localDataSource;

  SavingPlanRepositoryImpl(this.localDataSource);

  @override
  Future<void> create(SavingPlan plan) async {
    final model = SavingPlanModel.fromEntity(plan);

    await localDataSource.insert(model);
  }

  @override
  Future<void> update(SavingPlan plan) async {
    final model = SavingPlanModel.fromEntity(plan);

    final updated = await localDataSource.update(model);

    if (!updated) {
      throw StateError('Cannot update saving plan: ${plan.id} was not found.');
    }
  }

  @override
  Future<void> archive(String id) async {
    final archived = await localDataSource.archive(id, DateTime.now().toUtc());

    if (!archived) {
      throw StateError('Cannot archive saving plan: $id was not found.');
    }
  }

  @override
  Future<List<SavingPlan>> getAll({bool includeArchived = false}) async {
    final models = await localDataSource.getAll(
      includeArchived: includeArchived,
    );

    return models.map((model) => model.toEntity()).toList();
  }

  @override
  Future<SavingPlan?> getById(String id) async {
    final model = await localDataSource.getById(id);

    return model?.toEntity();
  }
}
