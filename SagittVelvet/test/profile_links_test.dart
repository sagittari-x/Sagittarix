import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/data/profile_links.dart';
import 'package:sagitt_velvet/models/models.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

class _FakeBridge implements ProfileLinkBridge {
  SharedProfileCard? puppy;
  ProfileLinks saved = const ProfileLinks();
  final published = <String>[];
  int withdrawn = 0;

  @override
  Future<ProfileLinks> loadLinks() async => saved;

  @override
  Future<void> saveLinks(ProfileLinks links) async => saved = links;

  @override
  Future<SharedProfileCard?> readPuppyCard() async => puppy;

  @override
  Future<void> publishCard(Profile me) async => published.add(me.nick);

  @override
  Future<void> withdrawCard() async => withdrawn++;
}

SharedProfileCard _puppyCard() => SharedProfileCard(
  owner: puppyCardOwner,
  appName: 'sagitt.puppy',
  name: 'Robin',
  level: 4,
  updatedAt: DateTime.utc(2026),
);

void main() {
  late _FakeBridge bridge;
  late DemoRepository repo;

  setUp(() {
    bridge = _FakeBridge()..puppy = _puppyCard();
    repo = DemoRepository(simulate: false, linkBridge: bridge);
  });
  tearDown(() => repo.dispose());

  test('nothing is linked or shared until the user asks', () async {
    await repo.refreshPuppyCard();
    expect(repo.linkedCard(repo.me), isNull);
    await repo.updateProfile(repo.me.copyWith(nick: 'Changed'));
    expect(bridge.published, isEmpty);
  });

  test('the puppy card shows on the own profile once enabled', () async {
    await repo.setShowPuppyCard(true);
    expect(repo.linkedCard(repo.me)?.name, 'Robin');
    expect(bridge.saved.showPuppyCard, isTrue);

    bridge.puppy = null;
    await repo.refreshPuppyCard();
    expect(repo.linkedCard(repo.me), isNull);
  });

  test('sharing publishes, follows edits and can be withdrawn', () async {
    await repo.setShareWithPuppy(true);
    expect(bridge.published, [repo.me.nick]);
    await repo.updateProfile(repo.me.copyWith(nick: 'Changed'));
    expect(bridge.published.last, 'Changed');
    await repo.setShareWithPuppy(false);
    expect(bridge.withdrawn, 1);
    await repo.updateProfile(repo.me.copyWith(nick: 'Again'));
    expect(bridge.published.last, 'Changed');
  });

  test('the shared card holds only the public basics', () {
    final card = velvetCardOf(repo.me);
    expect(card.name, repo.me.nick);
    expect(card.facts, ['${repo.me.age}', repo.me.city]);
    expect(card.contentKey, isNot(contains(repo.me.orientation.label)));
    expect(card.contentKey, isNot(contains(repo.me.about)));
  });

  test('some demo people show a linked card', () {
    expect(repo.profiles.where((p) => repo.linkedCard(p) != null), isNotEmpty);
  });
}
