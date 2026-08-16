class MemberBalance {
  final String memberId;
  final String name;
  final double totalContributed;
  final double totalShare;
  final double netBalance;

  const MemberBalance({
    required this.memberId,
    required this.name,
    required this.totalContributed,
    required this.totalShare,
    required this.netBalance,
  });

  MemberBalance copyWith({
    String? memberId,
    String? name,
    double? totalContributed,
    double? totalShare,
    double? netBalance,
  }) {
    return MemberBalance(
      memberId: memberId ?? this.memberId,
      name: name ?? this.name,
      totalContributed: totalContributed ?? this.totalContributed,
      totalShare: totalShare ?? this.totalShare,
      netBalance: netBalance ?? this.netBalance,
    );
  }
}
