import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import '../widgets/common.dart';

/// Live control of the toy the sub has connected.
class ToyScreen extends StatelessWidget {
  const ToyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final toy = dom.sub.toy;
    return DomPage(
      banner: const SectionBanner(
        art: 'card_toy',
        eyebrow: 'THEIR TOY, YOUR HAND',
        title: 'Toy control',
        text:
            'Drive the toy your sub has connected. You can never go above the '
            'limit they set, and their panic stops it at once.',
      ),
      children: [
        if (toy == null || !toy.connected)
          const GlassSurface(
            child: GlassEmptyState(
              title: 'No toy connected',
              message:
                  'When your sub connects a toy in their app, you take it '
                  'over from here.',
            ),
          )
        else ...[
          GlassSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTitle(
                  toy.name,
                  subtitle:
                      '${toy.backend} · their limit '
                      '${(toy.limit * 100).round()}%',
                  trailing: AccentTag(label: '${(toy.level * 100).round()}%'),
                ),
                Center(
                  child: Pulse(
                    radius: 70,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: domAccent.withValues(alpha: .1 + toy.level * .4),
                        boxShadow: sagittarixGlow(.2 + toy.level * .5, 40),
                      ),
                      child: Icon(
                        Icons.vibration_rounded,
                        size: 54,
                        color: accentLight(domAccent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Slider(
                  value: toy.level.clamp(0, toy.limit),
                  max: toy.limit,
                  divisions: 20,
                  label: '${(toy.level * 100).round()}%',
                  onChanged: (value) {
                    if (dom.activePattern != null) dom.stopToy();
                    dom.setToyLevel(value);
                  },
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // First, so nothing that changes width can move it.
                    FilledButton.icon(
                      onPressed: dom.stopToy,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Stop'),
                    ),
                    for (final p in DomController.patterns)
                      dom.activePattern == p
                          ? FilledButton.tonal(
                              onPressed: dom.stopToy,
                              child: Text('$p · on'),
                            )
                          : OutlinedButton(
                              onPressed: () => dom.startPattern(p),
                              child: Text(p),
                            ),
                  ],
                ),
                if (dom.toyError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    dom.toyError!,
                    style: const TextStyle(color: Color(0xFFFF8FA0)),
                  ),
                ],
              ],
            ),
          ),
          GlassSurface(
            child: Text(
              dom.isDemo
                  ? 'Demo: the slider only moves here. Pair your sub and it '
                        'drives their toy live over your home network.'
                  : 'Live on their toy. Never above their own limit of '
                        '${(toy.limit * 100).round()}%; their safeword and '
                        'panic stop it at once and lock you out.',
              style: const TextStyle(color: SagittarixColors.muted),
            ),
          ),
        ],
      ],
    );
  }
}
