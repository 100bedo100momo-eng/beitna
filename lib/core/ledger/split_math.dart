/// Splitting one expense across several categories.
///
/// Amounts are integers of piastres, so a 50/50 split of 101 piastres cannot
/// be exact. The rule here is deterministic and identical on both devices:
/// allocate the whole units first, then hand the remaining piastres to the
/// first categories in the list (which is always sorted by category id before
/// allocation). Both phones therefore produce the same split, and the sum is
/// always exactly the expense total — the invariant the SQL `CHECK` enforces.
library;

/// One line of a split expense.
class Split {
  const Split({required this.categoryId, required this.amountMinor});

  final String categoryId;
  final int amountMinor;

  bool get isPositive => amountMinor > 0;

  Map<String, Object?> toJson() => {
        'category_id': categoryId,
        'amount_minor': amountMinor,
      };

  factory Split.fromJson(Map<String, Object?> json) {
    return Split(
      categoryId: json['category_id'] as String? ?? '',
      amountMinor: (json['amount_minor'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  String toString() => 'Split($categoryId, $amountMinor)';
}

/// Splits [totalMinor] equally between [categoryIds], distributing the
/// remainder piastres to the first categories.
List<Split> allocateEqually(int totalMinor, List<String> categoryIds) {
  final ids = List<String>.from(categoryIds)..sort();
  if (ids.isEmpty) {
    return totalMinor == 0 ? const [] : [Split(categoryId: '', amountMinor: totalMinor)];
  }
  final base = totalMinor ~/ ids.length;
  var remainder = totalMinor - base * ids.length;
  final splits = <Split>[];
  for (final id in ids) {
    var amount = base;
    if (remainder > 0) {
      amount += 1;
      remainder -= 1;
    }
    splits.add(Split(categoryId: id, amountMinor: amount));
  }
  return splits;
}

/// Splits [totalMinor] by integer [weights] (for example `3` and `1` for
/// seventy-five / twenty-five percent). Weights must be positive.
List<Split> allocateByWeights(int totalMinor, List<WeightedCategory> weights) {
  if (weights.isEmpty) {
    throw ArgumentError('At least one weighted category is required');
  }
  var weightSum = 0;
  for (final w in weights) {
    if (w.weight <= 0) {
      throw ArgumentError('Weights must be positive, got ${w.weight}');
    }
    weightSum += w.weight;
  }
  final ordered = [...weights]..sort((a, b) => a.categoryId.compareTo(b.categoryId));
  final raw = <int>[];
  var assigned = 0;
  for (var i = 0; i < ordered.length; i++) {
    final exact = totalMinor * ordered[i].weight / weightSum;
    final floor = exact.floor();
    raw.add(floor);
    assigned += floor;
  }
  var remainder = totalMinor - assigned;
  // Largest fractional parts first, ties broken by category id (already
  // sorted), so both devices agree.
  final order = List<int>.generate(ordered.length, (i) => i);
  order.sort((a, b) {
    final fa = totalMinor * ordered[a].weight / weightSum - raw[a];
    final fb = totalMinor * ordered[b].weight / weightSum - raw[b];
    final cmp = fb.compareTo(fa);
    return cmp != 0 ? cmp : a.compareTo(b);
  });
  for (var i = 0; i < order.length && remainder > 0; i++) {
    raw[order[i]] += 1;
    remainder -= 1;
  }
  return [
    for (var i = 0; i < ordered.length; i++)
      if (raw[i] != 0) Split(categoryId: ordered[i].categoryId, amountMinor: raw[i]),
  ];
}

/// A category with a proportional weight.
class WeightedCategory {
  const WeightedCategory({required this.categoryId, required this.weight});

  final String categoryId;
  final int weight;
}

/// Splits [totalMinor] by whole percentages (`50`, `30`, `20`).
List<Split> allocateByPercentages(int totalMinor, List<WeightedCategory> weights) {
  return allocateByWeights(totalMinor, weights);
}

/// Validates that [splits] add up to exactly [totalMinor] and that every line
/// belongs to a real category. Throws [ArgumentError] otherwise.
void assertSplitsValid(List<Split> splits, int totalMinor, Set<String> knownIds) {
  var sum = 0;
  for (final split in splits) {
    if (split.amountMinor <= 0) {
      throw ArgumentError('Split amount must be positive: $split');
    }
    if (!knownIds.contains(split.categoryId)) {
      throw ArgumentError('Unknown category ${split.categoryId}');
    }
    sum += split.amountMinor;
  }
  if (sum != totalMinor) {
    throw ArgumentError('Splits sum to $sum but expense is $totalMinor');
  }
}

/// Returns `true` when [splits] cover more than one category.
bool hasMultipleCategories(List<Split> splits) => splits.length > 1;
