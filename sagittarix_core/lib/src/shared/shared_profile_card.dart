/// A small public card of a person's profile in one Sagittarix app, which
/// another app can show. The profiles stay separate: a card is only a
/// read-only snapshot, published and withdrawn by its owner, with no links.
library;

import 'dart:convert';

import 'shared_collection.dart';

/// Reserved collection id; cards travel with the shared collections but are
/// never listed as collections.
const sharedProfileCardId = '_profile_card';

class SharedCardBadge {
  const SharedCardBadge({required this.title, this.category = ''});

  final String title;
  final String category;

  Map<String, dynamic> toJson() => {'title': title, 'category': category};

  factory SharedCardBadge.fromJson(Map<String, dynamic> j) => SharedCardBadge(
    title: j['title'] as String? ?? '',
    category: j['category'] as String? ?? '',
  );
}

class SharedProfileCard {
  const SharedProfileCard({
    required this.owner,
    required this.appName,
    required this.name,
    required this.updatedAt,
    this.title = '',
    this.level,
    this.photoBase64,
    this.facts = const [],
    this.badges = const [],
  });

  /// Component id of the app the card comes from (e.g. `puppy`).
  final String owner;
  final String appName;
  final String name;
  final String title;
  final int? level;
  final String? photoBase64;

  /// Short plain details, e.g. age and city.
  final List<String> facts;
  final List<SharedCardBadge> badges;
  final DateTime updatedAt;

  Map<String, dynamic> _content() => {
    'owner': owner,
    'appName': appName,
    'name': name,
    'title': title,
    'level': ?level,
    'photoBase64': ?photoBase64,
    'facts': facts,
    'badges': [for (final b in badges) b.toJson()],
  };

  /// Changes only when something visible on the card changes.
  String get contentKey => jsonEncode(_content());

  SharedCollection toCollection() => SharedCollection(
    owner: owner,
    ownerName: appName,
    id: sharedProfileCardId,
    name: name,
    description: contentKey,
    items: const [],
    updatedAt: updatedAt,
  );

  /// Null when [c] is not a readable card.
  static SharedProfileCard? fromCollection(SharedCollection c) {
    if (c.id != sharedProfileCardId) return null;
    try {
      final j = jsonDecode(c.description) as Map<String, dynamic>;
      return SharedProfileCard(
        owner: c.owner,
        appName: j['appName'] as String? ?? c.ownerName,
        name: j['name'] as String? ?? c.name,
        title: j['title'] as String? ?? '',
        level: (j['level'] as num?)?.toInt(),
        photoBase64: j['photoBase64'] as String?,
        facts: [for (final f in j['facts'] as List? ?? const []) '$f'],
        badges: [
          for (final b in j['badges'] as List? ?? const [])
            if (b is Map<String, dynamic>) SharedCardBadge.fromJson(b),
        ],
        updatedAt: c.updatedAt,
      );
    } catch (_) {
      return null; // a broken card must not break the reader
    }
  }
}
