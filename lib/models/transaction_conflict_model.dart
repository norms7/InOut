import 'sync_mutation_model.dart';
import 'transaction_model.dart';

class TransactionConflictModel {
  final String mutationId;
  final String entityId;
  final SyncEntityType entityType;
  final SyncOperation operation;
  final int remoteVersion;
  final String createdAt;
  final TransactionModel? localTransaction;
  final TransactionModel? remoteTransaction;
  final List<TransactionModel> localTransferTransactions;
  final List<TransactionModel> remoteTransferTransactions;
  final bool transferSnapshotValid;

  const TransactionConflictModel({
    required this.mutationId,
    required this.entityId,
    this.entityType = SyncEntityType.transaction,
    required this.operation,
    required this.remoteVersion,
    required this.createdAt,
    required this.localTransaction,
    required this.remoteTransaction,
    this.localTransferTransactions = const [],
    this.remoteTransferTransactions = const [],
    this.transferSnapshotValid = true,
  });

  bool get isTransferPair => entityType == SyncEntityType.transferPair;

  bool get hasLinkedTransfer =>
      isTransferPair ||
      localTransaction?.transferGroupId != null ||
      remoteTransaction?.transferGroupId != null;

  bool get canResolve {
    if (isTransferPair) {
      return operation == SyncOperation.delete &&
          transferSnapshotValid &&
          _isCompletePair(localTransferTransactions) &&
          _isCompletePair(remoteTransferTransactions) &&
          _sameMembers(localTransferTransactions, remoteTransferTransactions) &&
          localTransferTransactions.every(
            (transaction) => transaction.deletedAt != null,
          );
    }
    return localTransaction != null && !hasLinkedTransfer;
  }

  bool get remoteTransferIsDeleted =>
      isTransferPair &&
      remoteTransferTransactions.isNotEmpty &&
      remoteTransferTransactions.every(
        (transaction) => transaction.deletedAt != null,
      );

  bool get hasValidRemoteTransferPair =>
      isTransferPair && _isCompletePair(remoteTransferTransactions);

  bool _isCompletePair(List<TransactionModel> transactions) {
    if (transactions.length != 2) return false;
    final outgoing = transactions
        .where((transaction) => transaction.type == TransactionType.expense)
        .toList();
    final incoming = transactions
        .where((transaction) => transaction.type == TransactionType.income)
        .toList();
    if (outgoing.length != 1 || incoming.length != 1) return false;

    final out = outgoing.single;
    final incomingTransaction = incoming.single;
    return out.transferGroupId == entityId &&
        incomingTransaction.transferGroupId == entityId &&
        out.userId == incomingTransaction.userId &&
        out.amountCentavos > 0 &&
        out.amountCentavos == incomingTransaction.amountCentavos &&
        out.walletId != incomingTransaction.walletId &&
        (out.deletedAt == null) == (incomingTransaction.deletedAt == null);
  }

  bool _sameMembers(
    List<TransactionModel> local,
    List<TransactionModel> remote,
  ) {
    final localIds = local.map((transaction) => transaction.id).toSet();
    final remoteIds = remote.map((transaction) => transaction.id).toSet();
    return localIds.length == 2 &&
        remoteIds.length == 2 &&
        localIds.containsAll(
          remote.map((transaction) => transaction.id),
        );
  }
}
