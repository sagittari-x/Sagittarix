import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_velvet/data/demo_repository.dart';
import 'package:sagitt_velvet/models/models.dart';

MeetupDraft _draft({int ageMin = 18, int ageMax = 70}) => MeetupDraft(
  kind: MeetupKind.drinks,
  city: 'Warszawa',
  date: DateTime(2030),
  dayPart: DayPart.evening,
  ageMin: ageMin,
  ageMax: ageMax,
  expectations: 'Good company',
  description: 'One drink, maybe two.',
);

void main() {
  group('without simulation', () {
    late DemoRepository repo;

    setUp(() => repo = DemoRepository(simulate: false));

    test('an explicit photo is marked, and only the receiver reveals it',
        () async {
      await repo.sendPhoto('c-p0', explicit: true);
      final sent = repo.conversation('c-p0')!.messages.last;
      expect(sent.explicit, isTrue);
      expect(sent.revealed, isFalse);
      await repo.revealPhoto('c-p0', sent.id);
      expect(repo.conversation('c-p0')!.messages.last.revealed, isTrue);
    });

    test('a report is kept and can block at once', () async {
      final target = repo.profiles.first;
      await repo.report(target.id, ReportReason.underage, '  Says 16 in chat ');
      expect(repo.sentReports.single.reason.urgent, isTrue);
      expect(repo.sentReports.single.details, 'Says 16 in chat');
      await repo.block(target.id);
      expect(repo.profile(target.id), isNull);
    });
    tearDown(() => repo.dispose());

    test('opening a thread marks it and its notification as read', () async {
      expect(repo.unreadMessages, 1);
      expect(repo.unreadNotifications, 1);
      await repo.setActiveConversation('c-p0');
      expect(repo.unreadMessages, 0);
      expect(repo.unreadNotifications, 0);
    });

    test('an empty conversation stays out of the list until used', () async {
      final id = await repo.ensureConversation('p5');
      expect(repo.conversations.any((c) => c.id == id), isFalse);
      await repo.sendText(id, '  hello  ');
      expect(repo.conversations.first.id, id);
      expect(repo.conversation(id)!.messages.single.text, 'hello');
      await repo.sendText(id, '   ');
      expect(repo.conversation(id)!.messages, hasLength(1));
    });

    test('blocking hides a person everywhere until unblocked', () async {
      await repo.setActiveConversation('c-p0');
      await repo.toggleFavorite('p0');
      await repo.block('p0');

      expect(repo.profile('p0'), isNull);
      expect(repo.profiles.any((p) => p.id == 'p0'), isFalse);
      expect(repo.favorites.any((p) => p.id == 'p0'), isFalse);
      expect(repo.conversations.any((c) => c.peerId == 'p0'), isFalse);
      expect(repo.meetups.any((m) => m.authorId == 'p0'), isFalse);
      expect(repo.notifications.any((n) => n.profileId == 'p0'), isFalse);
      expect(repo.activeConversationId, isNull);
      expect(repo.blockedProfiles.single.id, 'p0');

      await repo.unblock('p0');
      expect(repo.profile('p0'), isNotNull);
    });

    test('deleting the open conversation closes it', () async {
      await repo.setActiveConversation('c-p2');
      await repo.deleteConversation('c-p2');
      expect(repo.conversation('c-p2'), isNull);
      expect(repo.activeConversationId, isNull);
    });

    test('interest respects the age range and can be withdrawn', () async {
      final meetup = repo.meetups.firstWhere((m) => m.id == 'm1');
      expect(meetup.acceptsAge(repo.me.age), isTrue);
      expect(await repo.toggleInterest('m1'), isTrue);
      expect(
        repo.meetups.firstWhere((m) => m.id == 'm1').interestedIds,
        contains('me'),
      );
      expect(await repo.toggleInterest('m1'), isTrue);
      expect(
        repo.meetups.firstWhere((m) => m.id == 'm1').interestedIds,
        isNot(contains('me')),
      );

      await repo.updateProfile(repo.me.copyWith(age: 60));
      expect(await repo.toggleInterest('m1'), isFalse);
    });

    test('own meetups can be published and removed', () async {
      await repo.publishMeetup(_draft());
      final mine = repo.meetups.singleWhere((m) => m.authorId == 'me');
      expect(await repo.toggleInterest(mine.id), isFalse);
      await repo.deleteMeetup(mine.id);
      expect(repo.meetups.any((m) => m.authorId == 'me'), isFalse);
      await repo.deleteMeetup('m1');
      expect(repo.meetups.any((m) => m.id == 'm1'), isTrue);
    });

    test('the own profile cannot go below the adult age', () {
      final me = repo.me;
      expect(() => me.copyWith(age: 17), throwsA(isA<AssertionError>()));
    });

    test('moving to another city changes distances', () async {
      final person = repo.profile('p8')!;
      final before = repo.distanceKm(person);
      await repo.updateProfile(repo.me.copyWith(city: 'Kraków'));
      expect(repo.distanceKm(person), lessThan(before));
    });
  });

  group('with simulation', () {
    test('a message is delivered, read and answered', () {
      fakeAsync((time) {
        final repo = DemoRepository();
        repo.setActiveConversation('c-p0');
        repo.sendText('c-p0', 'Tonight works.');
        ChatMessage mine() =>
            repo.conversation('c-p0')!.messages.lastWhere((m) => m.fromMe);

        expect(mine().status, MessageStatus.sent);
        time.elapse(const Duration(milliseconds: 600));
        expect(mine().status, MessageStatus.delivered);
        time.elapse(const Duration(seconds: 1));
        expect(mine().status, MessageStatus.read);
        time.elapse(const Duration(seconds: 1));
        expect(repo.conversation('c-p0')!.peerTyping, isTrue);
        time.elapse(const Duration(seconds: 5));
        final thread = repo.conversation('c-p0')!;
        expect(thread.peerTyping, isFalse);
        expect(thread.messages.last.fromMe, isFalse);
        expect(thread.unreadCount, 0);
        repo.dispose();
      });
    });

    test('privacy settings: no read receipts, no explicit photos', () {
      fakeAsync((time) {
        final repo = DemoRepository();
        repo.updateSettings(
          repo.settings.copyWith(
            readReceipts: false,
            explicitFrom: PhotoPermission.nobody,
          ),
        );
        repo.setActiveConversation('c-p0');
        repo.sendPhoto('c-p0', explicit: true);
        time.elapse(const Duration(seconds: 10));
        final thread = repo.conversation('c-p0')!;
        final mine = thread.messages.lastWhere((m) => m.fromMe);
        expect(mine.status, MessageStatus.delivered); // never "read"
        final last = thread.messages.last;
        expect(last.fromMe, isFalse);
        expect(last.photo, isNull);
        expect(last.text, contains('kept it out'));
        repo.dispose();
      });
    });

    test('a reply to a closed thread is unread and notifies', () {
      fakeAsync((time) {
        final repo = DemoRepository();
        repo.sendText('c-p2', 'Still awake?');
        final before = repo.unreadNotifications;
        time.elapse(const Duration(seconds: 8));
        expect(repo.conversation('c-p2')!.unreadCount, 1);
        expect(repo.unreadNotifications, before + 1);
        repo.dispose();
      });
    });

    test('nothing arrives from someone blocked meanwhile', () {
      fakeAsync((time) {
        final repo = DemoRepository();
        repo.sendText('c-p2', 'Still awake?');
        repo.block('p2');
        final before = repo.notifications.length;
        time.elapse(const Duration(seconds: 15));
        expect(repo.notifications, hasLength(before));
        repo.dispose();
      });
    });

    test('a gallery request is granted', () {
      fakeAsync((time) {
        final repo = DemoRepository();
        repo.requestGallery('p0');
        expect(repo.galleryAccess('p0'), GalleryAccess.requested);
        time.elapse(const Duration(seconds: 5));
        expect(repo.galleryAccess('p0'), GalleryAccess.granted);
        repo.dispose();
      });
    });
  });
}
