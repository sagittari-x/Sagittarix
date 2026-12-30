// What the Dom sees of the sub comes from the sub's sagitt.puppy or
// sagitt.kitty hub (`SubStatus` and friends in sagittarix_core). The rest
// here is the Dom's own side: discipline, suggestions and the outbox.

export 'package:sagittarix_core/dom_link.dart'
    show
        ActiveTask,
        Discipline,
        DomCommand,
        DomCommandType,
        DomMedia,
        DomRule,
        DomRuleTrigger,
        HistoryEntry,
        HistoryKind,
        LockEvent,
        LockSession,
        OnApproval,
        ScheduledOrder,
        SubApp,
        SubBeg,
        SubStatus,
        SubTask,
        SubWeek,
        Suggestion,
        SuggestionKind,
        SuggestionState,
        ToyState,
        domClock,
        domWhen,
        formatDomMinutes;

import 'package:sagittarix_core/dom_link.dart' show DomCommand;

/// A command waiting in the Dom app until the sub's hub can be reached.
class PendingCommand {
  const PendingCommand(this.at, this.text, {this.command});

  final DateTime at;
  final String text;

  /// The order itself; null for the demo's examples.
  final DomCommand? command;

  factory PendingCommand.fromJson(Map<String, dynamic> json) {
    final command = DomCommand.fromJson(
      Map<String, dynamic>.from(json['command'] as Map),
    );
    return PendingCommand(command.at, command.label, command: command);
  }

  Map<String, Object?> toJson() => {'command': command?.toJson()};
}

/// Several orders under one name ("Bedtime"), run at once or planned. Kept
/// on the Dom's side; the sub's app runs each step with its own logic.
class DomRitual {
  const DomRitual({required this.id, required this.name, required this.steps});

  final String id;
  final String name;

  /// Each step is an order without an id (`type` and `args`).
  final List<DomCommand> steps;

  Map<String, Object?> toArgs() => {
    'name': name,
    'steps': [
      for (final step in steps) {'type': step.type.name, 'args': step.args},
    ],
  };

  factory DomRitual.fromJson(Map<String, dynamic> json) => DomRitual(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    steps: [
      for (final raw in json['steps'] as List? ?? const [])
        DomCommand.fromJson({
          'id': '',
          ...Map<String, dynamic>.from(raw as Map),
        }),
    ],
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'steps': [
      for (final step in steps) {'type': step.type.name, 'args': step.args},
    ],
  };
}
