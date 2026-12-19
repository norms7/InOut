import 'sync_mutation_model.dart';
import 'transaction_model.dart';

class TransactionConflictModel {
  final String mutationId;
  final String entityId;
  final SyncOperation operation;
  final int remoteVersion;
  final String createdAt;
  final TransactionModel? localTransaction;
  final TransactionModel? remoteTransaction;

  const TransactionConflictModel({
    required this.mutationId,
    required this.entityId,
    required this.operation,
    required this.remoteVersion,
    required this.createdAt,
    required this.localTransaction,
    required this.remoteTransaction,
  });

  bool get hasLinkedTransfer =>
      localTransaction?.transferGroupId != null ||
      remoteTransaction?.transferGroupId != null;

  bool get canResolve => localTransaction != null && !hasLinkedTransfer;
}
