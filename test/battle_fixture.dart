import 'package:pocket_time/game.dart';

/// A fixed loadout isolates turn rules from the order of level-up lessons.
Member battler(int id, List<int> moves, {int level = 40, int slot = 0}) {
  final m = Member(
    id,
    false,
    (level - 1) * Member.levelCost,
    List.filled(6, 15),
    abilitySlot: slot,
  );
  return Member.read({
    ...m.toJson(),
    'moves': {
      'slots': moves,
      'pp': {for (final i in moves) '$i': moveDex[i]!.maxPp},
    },
  }, version: 5);
}
