class SavingsAccountModel {
  const SavingsAccountModel({
    this.id,
    required this.name,
    required this.balance,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final int balance;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'balance': balance,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory SavingsAccountModel.fromMap(Map<String, Object?> map) {
    return SavingsAccountModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      balance: map['balance'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class TransactionModel {
  const TransactionModel({
    this.id,
    required this.accountId,
    required this.type,
    required this.amount,
    required this.reason,
    required this.createdAt,
  });

  static const String incomeType = 'IN';
  static const String expenseType = 'OUT';

  final int? id;
  final int accountId;
  final String type;
  final int amount;
  final String reason;
  final DateTime createdAt;

  bool get isIncome => type == incomeType;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'account_id': accountId,
      'type': type,
      'amount': amount,
      'reason': reason,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory TransactionModel.fromMap(Map<String, Object?> map) {
    return TransactionModel(
      id: map['id'] as int?,
      accountId: map['account_id'] as int,
      type: map['type'] as String,
      amount: map['amount'] as int,
      reason: map['reason'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
