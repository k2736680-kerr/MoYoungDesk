import 'dart:convert';

class DeskEntry {
  final String id;
  final String name;
  final String group;
  final bool favorite;
  const DeskEntry(this.id,
      {this.name = '', this.group = '', this.favorite = false});

  DeskEntry toggle() =>
      DeskEntry(id, name: name, group: group, favorite: !favorite);

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'group': group, 'favorite': favorite};

  static Map<String, DeskEntry> decode(String raw) {
    if (raw.isEmpty) return {};
    final result = <String, DeskEntry>{};
    for (final row in jsonDecode(raw) as List) {
      final entry = DeskEntry(row['id'],
          name: row['name'], group: row['group'], favorite: row['favorite']);
      result[entry.id] = entry;
    }
    return result;
  }

  bool matches(String query, String extra) {
    final term = query.trim().toLowerCase();
    return id.toLowerCase().contains(term.replaceAll(' ', '')) ||
        '$name $group $extra'.toLowerCase().contains(term);
  }
}
