import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../shared/shared_profile_card.dart';
import 'sagittarix_theme.dart';

/// Read-only view of a profile card from another Sagittarix app. It has no
/// actions and links nowhere.
class SagittarixProfileCardView extends StatelessWidget {
  const SagittarixProfileCardView({super.key, required this.card});

  final SharedProfileCard card;

  Uint8List? get _photo {
    final data = card.photoBase64;
    if (data == null) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final photo = _photo;
    final initial = card.name.trim().isEmpty
        ? '?'
        : card.name.trim().substring(0, 1).toUpperCase();
    final level = card.level;

    return GlassBox(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: SagittarixColors.snack,
                  border: Border.all(color: accent, width: 2),
                  boxShadow: accentGlow(accent, .4, 14),
                ),
                child: photo == null
                    ? Text(
                        initial,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : Image.memory(
                        photo,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -.5),
                        errorBuilder: (_, _, _) => Text(initial),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name.trim().isEmpty ? card.appName : card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    if (card.title.trim().isNotEmpty)
                      Text(
                        card.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              if (level != null) ...[
                const SizedBox(width: 8),
                StatPill(label: 'LEVEL $level'),
              ],
            ],
          ),
          if (card.facts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(card.facts.join(' · '), style: text.bodySmall),
          ],
          if (card.badges.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final badge in card.badges)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.emoji_events_rounded,
                      size: 16,
                      color: accentLight(accent),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        badge.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
