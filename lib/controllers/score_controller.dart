import '../models/models.dart';

enum ScoreStatus {
  all('全部成绩'),
  numeric('数值成绩'),
  other('等级 / 其他'),
  failed('未通过');

  final String label;
  const ScoreStatus(this.label);

  bool matches(Score score) {
    final value = score.value.trim();
    final number = double.tryParse(value);
    switch (this) {
      case ScoreStatus.all:
        return true;
      case ScoreStatus.numeric:
        return number != null && number.isFinite;
      case ScoreStatus.other:
        return number == null || !number.isFinite;
      case ScoreStatus.failed:
        return (number != null && number.isFinite && number < 60) ||
            const {'不及格', '不合格', '未通过'}.contains(value);
    }
  }
}

enum ScoreSort {
  original('原始顺序'),
  scoreDesc('分数从高到低'),
  scoreAsc('分数从低到高'),
  creditDesc('学分从高到低');

  final String label;
  const ScoreSort(this.label);
}

class ScoreTools {
  final String query;
  final String? category;
  final ScoreStatus status;
  final ScoreSort sort;
  final bool manual;
  final Set<int> selected;

  const ScoreTools({
    this.query = '',
    this.category,
    this.status = ScoreStatus.all,
    this.sort = ScoreSort.original,
    this.manual = false,
    this.selected = const {},
  });

  bool get hasFilters =>
      query.trim().isNotEmpty ||
      category != null ||
      status != ScoreStatus.all ||
      sort != ScoreSort.original;

  ScoreTools resetFilters() => ScoreTools(
    query: '',
    category: null,
    status: ScoreStatus.all,
    sort: ScoreSort.original,
    manual: manual,
    selected: selected,
  );

  ScoreTools copyWith({
    String? query,
    String? category,
    bool clearCategory = false,
    ScoreStatus? status,
    ScoreSort? sort,
    bool? manual,
    Set<int>? selected,
  }) {
    return ScoreTools(
      query: query ?? this.query,
      category: clearCategory ? null : (category ?? this.category),
      status: status ?? this.status,
      sort: sort ?? this.sort,
      manual: manual ?? this.manual,
      selected: selected ?? this.selected,
    );
  }
}

class IndexedScore {
  final int index;
  final Score score;

  const IndexedScore(this.index, this.score);
}

List<IndexedScore> filterScores(List<Score> scores, ScoreTools tools) {
  final result = <IndexedScore>[];
  for (var i = 0; i < scores.length; i++) {
    final s = scores[i];
    final matchesQuery = s.name.toLowerCase().contains(
      tools.query.trim().toLowerCase(),
    );
    final matchesCategory =
        tools.category == null || s.category.trim() == tools.category;
    final matchesStatus = tools.status.matches(s);

    if (matchesQuery && matchesCategory && matchesStatus) {
      result.add(IndexedScore(i, s));
    }
  }

  double? number(Score s) {
    final v = double.tryParse(s.value.trim());
    return (v != null && v.isFinite) ? v : null;
  }

  switch (tools.sort) {
    case ScoreSort.original:
      return result;
    case ScoreSort.scoreDesc:
      result.sort((a, b) {
        final na = number(a.score);
        final nb = number(b.score);
        if (na == null && nb == null) return 0;
        if (na == null) return 1;
        if (nb == null) return -1;
        return nb.compareTo(na);
      });
      return result;
    case ScoreSort.scoreAsc:
      result.sort((a, b) {
        final na = number(a.score);
        final nb = number(b.score);
        if (na == null && nb == null) return 0;
        if (na == null) return 1;
        if (nb == null) return -1;
        return na.compareTo(nb);
      });
      return result;
    case ScoreSort.creditDesc:
      result.sort((a, b) {
        final ca = a.score.credit;
        final cb = b.score.credit;
        if (ca == null && cb == null) return 0;
        if (ca == null) return 1;
        if (cb == null) return -1;
        return cb.compareTo(ca);
      });
      return result;
  }
}

List<Score> scoresForSummary(List<Score> scores, ScoreTools tools) {
  if (tools.manual) {
    return [
      for (var i = 0; i < scores.length; i++)
        if (tools.selected.contains(i)) scores[i],
    ];
  } else {
    return filterScores(scores, tools).map((e) => e.score).toList();
  }
}
