import '../models/post.dart';

// The one hard line of SagittBrowser: no sexualised minors, drawn or not.
// Everything else stays as explicit as the sites and the user's own
// filters allow; this list cannot be switched off, is applied to search
// results, favorites, followed tags, folders shared with sagitt.puppy /
// sagitt.kitty and data coming in from device sync.
//
// Tags are matched in their booru form (lowercase, words joined by `_`).

/// Tags blocked as a whole.
const _blockedTags = {
  'loli',
  'lolicon',
  'shota',
  'shotacon',
  'toddlercon',
  'toddler',
  'child',
  'children',
  'kid',
  'kids',
  'minor',
  'underage',
  'preteen',
  'young',
  'younger',
  'infant',
  'baby',
  'cub',
  'aged_down',
  'kindergarten',
  'elementary_school',
  'elementary_school_student',
  'middle_school',
  'middle_school_student',
  'randoseru',
};

/// Parts that block any tag containing them (`oppai_loli`, `shota_on_top`,
/// `child_on_child`).
const _blockedParts = ['loli', 'shota', 'toddler', 'underage', 'preteen'];

/// Lolita fashion is a clothing style worn by adults, not a tag about age;
/// these names contain "loli" but are not blocked on their own (a post that
/// also carries `loli` still is).
const _fashionTags = {
  'lolita_fashion',
  'gothic_lolita',
  'sweet_lolita',
  'classic_lolita',
  'punk_lolita',
  'wa_lolita',
  'qi_lolita',
  'lolita_hairband',
  'lolita_dress',
};

/// The main blocked tags, excluded in the query itself where a site has no
/// tag limit, so result pages are not thinned out by the filter below.
const hardBlockedQueryTags = ['loli', 'shota', 'lolicon', 'shotacon'];

/// Whether [tag] is one the app never shows or keeps.
bool isHardBlockedTag(String tag) {
  final t = tag.trim().toLowerCase().replaceAll(' ', '_');
  if (t.isEmpty) return false;
  final bare = t.startsWith('-') ? t.substring(1) : t;
  if (_fashionTags.contains(bare)) return false;
  if (_blockedTags.contains(bare)) return true;
  if (bare.startsWith('child_') || bare.endsWith('_child')) return true;
  return _blockedParts.any(bare.contains);
}

/// Whether [post] carries any hard-blocked tag.
bool isHardBlockedPost(Post post) => post.allTags.any(isHardBlockedTag);

/// Whether a search asks for a hard-blocked tag (a `-tag` exclusion is
/// fine).
bool searchesHardBlocked(String query) => query
    .split(RegExp(r'\s+'))
    // "~tag" is an "or" search on Danbooru-type sites.
    .map((tag) => tag.startsWith('~') ? tag.substring(1) : tag)
    .any((tag) => !tag.startsWith('-') && isHardBlockedTag(tag));
