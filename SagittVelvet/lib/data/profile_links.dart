import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

const velvetCardOwner = 'velvet';
const puppyCardOwner = 'puppy';

/// Both directions are off until the user turns them on.
class ProfileLinks {
  const ProfileLinks({this.showPuppyCard = false, this.shareWithPuppy = false});

  final bool showPuppyCard;
  final bool shareWithPuppy;

  ProfileLinks copyWith({bool? showPuppyCard, bool? shareWithPuppy}) =>
      ProfileLinks(
        showPuppyCard: showPuppyCard ?? this.showPuppyCard,
        shareWithPuppy: shareWithPuppy ?? this.shareWithPuppy,
      );
}

/// The card sagitt.puppy may show. It carries nothing beyond what is listed
/// here: no messages, favorites, orientation or location beyond the city.
SharedProfileCard velvetCardOf(Profile me, {String? photoBase64}) =>
    SharedProfileCard(
      owner: velvetCardOwner,
      appName: 'Sagitt.Velvet',
      name: me.nick,
      title: me.expectations,
      photoBase64: photoBase64,
      facts: ['${me.age}', me.city],
      updatedAt: DateTime.now(),
    );

/// Connects the demo to the other Sagittarix apps on this device.
abstract class ProfileLinkBridge {
  Future<ProfileLinks> loadLinks();
  Future<void> saveLinks(ProfileLinks links);
  Future<SharedProfileCard?> readPuppyCard();
  Future<void> publishCard(Profile me);
  Future<void> withdrawCard();
}

class SagittarixProfileLinkBridge implements ProfileLinkBridge {
  const SagittarixProfileLinkBridge();

  static const _showKey = 'velvet.show_puppy_card';
  static const _shareKey = 'velvet.share_with_puppy';

  @override
  Future<ProfileLinks> loadLinks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ProfileLinks(
        showPuppyCard: prefs.getBool(_showKey) ?? false,
        shareWithPuppy: prefs.getBool(_shareKey) ?? false,
      );
    } catch (_) {
      return const ProfileLinks();
    }
  }

  @override
  Future<void> saveLinks(ProfileLinks links) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showKey, links.showPuppyCard);
    await prefs.setBool(_shareKey, links.shareWithPuppy);
  }

  @override
  Future<SharedProfileCard?> readPuppyCard() async {
    try {
      return await SharedProfiles.read(puppyCardOwner);
    } catch (_) {
      return null; // no shared storage here, or nothing readable
    }
  }

  @override
  Future<void> publishCard(Profile me) async {
    try {
      final asset = me.mainPhoto?.asset;
      String? photo;
      if (asset != null) {
        final bytes = await rootBundle.load(asset);
        photo = base64Encode(bytes.buffer.asUint8List());
      }
      await SharedProfiles.publish(velvetCardOf(me, photoBase64: photo));
    } catch (_) {
      // Sharing is a convenience; the profile itself is already saved.
    }
  }

  @override
  Future<void> withdrawCard() async {
    try {
      await SharedProfiles.unpublish(velvetCardOwner);
    } catch (_) {
      // Nothing was shared from here.
    }
  }
}
