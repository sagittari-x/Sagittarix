import 'dart:convert';

import '../models/models.dart';

const _unset = Object();

Set<T> _enums<T extends Enum>(List<T> values, Object? names) {
  final wanted = (names as List<Object?>? ?? const []).toSet();
  return values.where((v) => wanted.contains(v.name)).toSet();
}

List<String> _names(Iterable<Enum> values) =>
    values.map((v) => v.name).toList()..sort();

class SearchFilters {
  const SearchFilters({
    this.query = '',
    this.ageMin = minimumAge,
    this.ageMax = maximumAge,
    this.genders = const {},
    this.orientations = const {},
    this.city,
    this.maxDistanceKm,
    this.onlineOnly = false,
    this.availability = const {},
    this.connectionTypes = const {},
    this.withPhotos = false,
    this.verifiedOnly = false,
    this.roles = const {},
    this.kinks = const {},
    this.hideClashes = false,
  });

  final String query;
  final int ageMin;
  final int ageMax;
  final Set<Gender> genders;
  final Set<SexualOrientation> orientations;
  final String? city;
  final double? maxDistanceKm;
  final bool onlineOnly;
  final Set<Availability> availability;
  final Set<ConnectionType> connectionTypes;
  final bool withPhotos;
  final bool verifiedOnly;

  /// Any of these roles.
  final Set<KinkRole> roles;

  /// Into at least one of these.
  final Set<Kink> kinks;

  /// Leaves out people whose kinks hit my hard limits, or the other way.
  final bool hideClashes;

  /// Everything except the free-text query, which is never saved.
  Map<String, Object?> toJson() => {
    'ageMin': ageMin,
    'ageMax': ageMax,
    'genders': _names(genders),
    'orientations': _names(orientations),
    'city': city,
    'maxDistanceKm': maxDistanceKm,
    'onlineOnly': onlineOnly,
    'availability': _names(availability),
    'connectionTypes': _names(connectionTypes),
    'withPhotos': withPhotos,
    'verifiedOnly': verifiedOnly,
    'roles': _names(roles),
    'kinks': _names(kinks),
    'hideClashes': hideClashes,
  };

  factory SearchFilters.fromJson(Map<String, Object?> json) {
    final city = json['city'] as String?;
    final ageMin = (json['ageMin'] as num? ?? minimumAge).toInt();
    final ageMax = (json['ageMax'] as num? ?? maximumAge).toInt();
    final low = ageMin.clamp(minimumAge, maximumAge);
    return SearchFilters(
      ageMin: low,
      ageMax: ageMax.clamp(low, maximumAge),
      genders: _enums(Gender.values, json['genders']),
      orientations: _enums(SexualOrientation.values, json['orientations']),
      city: velvetCities.containsKey(city) ? city : null,
      maxDistanceKm: (json['maxDistanceKm'] as num?)?.toDouble(),
      onlineOnly: json['onlineOnly'] as bool? ?? false,
      availability: _enums(Availability.values, json['availability']),
      connectionTypes: _enums(ConnectionType.values, json['connectionTypes']),
      withPhotos: json['withPhotos'] as bool? ?? false,
      verifiedOnly: json['verifiedOnly'] as bool? ?? false,
      roles: _enums(KinkRole.values, json['roles']),
      kinks: _enums(Kink.values, json['kinks']),
      hideClashes: json['hideClashes'] as bool? ?? false,
    );
  }

  /// Same filters, whatever the free-text query.
  bool sameFiltersAs(SearchFilters other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());

  /// Number of filters in use; the free-text query is counted separately.
  int get activeCount => [
    ageMin != minimumAge || ageMax != maximumAge,
    genders.isNotEmpty,
    orientations.isNotEmpty,
    city != null,
    maxDistanceKm != null,
    onlineOnly,
    availability.isNotEmpty,
    connectionTypes.isNotEmpty,
    withPhotos,
    verifiedOnly,
    roles.isNotEmpty,
    kinks.isNotEmpty,
    hideClashes,
  ].where((active) => active).length;

  SearchFilters copyWith({
    String? query,
    int? ageMin,
    int? ageMax,
    Set<Gender>? genders,
    Set<SexualOrientation>? orientations,
    Object? city = _unset,
    Object? maxDistanceKm = _unset,
    bool? onlineOnly,
    Set<Availability>? availability,
    Set<ConnectionType>? connectionTypes,
    bool? withPhotos,
    bool? verifiedOnly,
    Set<KinkRole>? roles,
    Set<Kink>? kinks,
    bool? hideClashes,
  }) => SearchFilters(
    query: query ?? this.query,
    ageMin: ageMin ?? this.ageMin,
    ageMax: ageMax ?? this.ageMax,
    genders: genders ?? this.genders,
    orientations: orientations ?? this.orientations,
    city: identical(city, _unset) ? this.city : city as String?,
    maxDistanceKm: identical(maxDistanceKm, _unset)
        ? this.maxDistanceKm
        : maxDistanceKm as double?,
    onlineOnly: onlineOnly ?? this.onlineOnly,
    availability: availability ?? this.availability,
    connectionTypes: connectionTypes ?? this.connectionTypes,
    withPhotos: withPhotos ?? this.withPhotos,
    verifiedOnly: verifiedOnly ?? this.verifiedOnly,
    roles: roles ?? this.roles,
    kinks: kinks ?? this.kinks,
    hideClashes: hideClashes ?? this.hideClashes,
  );
}

bool matchesFilters(
  Profile p,
  SearchFilters f,
  GeoPoint origin, {
  Profile? me,
}) {
  if (p.age < f.ageMin || p.age > f.ageMax) return false;
  if (f.genders.isNotEmpty && !f.genders.contains(p.gender)) return false;
  if (f.orientations.isNotEmpty && !f.orientations.contains(p.orientation)) {
    return false;
  }
  if (f.city != null && p.city != f.city) return false;
  final maxDistance = f.maxDistanceKm;
  if (maxDistance != null && origin.distanceTo(p.location) > maxDistance) {
    return false;
  }
  if (f.onlineOnly && !p.online) return false;
  if (f.availability.isNotEmpty && !f.availability.contains(p.availability)) {
    return false;
  }
  if (f.connectionTypes.isNotEmpty &&
      !f.connectionTypes.any(p.lookingFor.contains)) {
    return false;
  }
  if (f.withPhotos && p.photos.isEmpty) return false;
  if (f.verifiedOnly && !p.verified) return false;
  if (f.roles.isNotEmpty && !f.roles.contains(p.role)) return false;
  if (f.kinks.isNotEmpty && !f.kinks.any(p.kinks.contains)) return false;
  if (f.hideClashes && me != null && kinkClashes(me, p).isNotEmpty) {
    return false;
  }

  final query = f.query.trim().toLowerCase();
  if (query.isEmpty) return true;
  return [
    p.nick,
    p.city,
    p.expectations,
    ...p.interests,
    ...p.kinks.map((k) => k.label),
    ?p.role?.label,
  ].any((field) => field.toLowerCase().contains(query));
}

/// Matching profiles: people online first, then the closest ones.
List<Profile> searchProfiles(
  Iterable<Profile> profiles,
  SearchFilters filters,
  GeoPoint origin, {
  Profile? me,
}) {
  final results = profiles
      .where((p) => matchesFilters(p, filters, origin, me: me))
      .toList();
  results.sort((a, b) {
    if (a.online != b.online) return a.online ? -1 : 1;
    return origin
        .distanceTo(a.location)
        .compareTo(origin.distanceTo(b.location));
  });
  return results;
}
