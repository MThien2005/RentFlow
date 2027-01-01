import '../repositories/manager_activation_repository.dart';

class ActivateManagerAccount {
  const ActivateManagerAccount(this._repository);

  final ManagerActivationRepository _repository;

  Future<void> begin({required String email, required String password}) =>
      _repository.begin(email: email, password: password);

  Future<void> complete(String activationCode) =>
      _repository.completeActivation(activationCode);
}
