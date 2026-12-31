abstract interface class ManagerActivationRepository {
  Future<void> begin({required String email, required String password});

  Future<void> completeActivation(String activationCode);
}
