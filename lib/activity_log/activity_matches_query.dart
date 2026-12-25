bool activityMatchesQuery(String activity, String query) {
  final normalizedQuery = query.trim();
  if (normalizedQuery.isEmpty) return true;
  if (!normalizedQuery.contains('*')) {
    return activity.toLowerCase().contains(normalizedQuery.toLowerCase());
  }
  final wildcardPattern =
      RegExp.escape(normalizedQuery).replaceAll(r'\*', '.*');
  return RegExp(wildcardPattern, caseSensitive: false, dotAll: true)
      .hasMatch(activity);
}
