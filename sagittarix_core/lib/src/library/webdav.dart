import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

// WebDAV folders as Library sources: listing them, and the logins they need.
//
// A source is stored as its plain address. The login lives in this device's
// preferences instead, because addresses also reach favourites, backup files
// and the Dom's catalog.

const webDavLoginsKey = 'library_webdav_logins';

/// Source address → its `Authorization` header.
Map<String, String>? _logins;

Future<Map<String, String>> loadWebDavLogins() async {
  if (_logins case final logins?) return logins;
  final saved = (await SharedPreferences.getInstance()).getString(
    webDavLoginsKey,
  );
  return _logins ??= {
    if (saved != null) ...(jsonDecode(saved) as Map).cast<String, String>(),
  };
}

/// Remembers the login of the source at [base]; null forgets it.
Future<void> setWebDavLogin(String base, String? login) async {
  final logins = await loadWebDavLogins();
  if (logins[base] == login) return;
  login == null ? logins.remove(base) : logins[base] = login;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(webDavLoginsKey, jsonEncode(logins));
}

/// The login of the source at [base], once [loadWebDavLogins] has run.
String? webDavLogin(String base) => _logins?[base];

// shortcut: Basic login only, add Digest when a server refuses Basic.
String webDavAuth(String user, String password) =>
    'Basic ${base64Encode(utf8.encode('$user:$password'))}';

/// The headers [url] needs, or null when it belongs to no saved login. The
/// closest source wins when one lies inside another.
Map<String, String>? webDavHeaders(String url) {
  String? best;
  for (final base in _logins?.keys ?? const <String>[]) {
    if (url.startsWith(base) && base.length > (best?.length ?? 0)) best = base;
  }
  return best == null ? null : {'Authorization': _logins![best]!};
}

bool isWebDavSource(String source) =>
    source.startsWith('https://') || source.startsWith('http://');

/// The typed [address] as a source: http(s) only, ending in a slash, without
/// a login or query. Null when it is not one.
Uri? webDavBase(String address) {
  final uri = Uri.tryParse(address.trim());
  if (uri == null || uri.host.isEmpty || !isWebDavSource('$uri')) return null;
  final root = Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/',
  );
  try {
    // Encoded the same way as the addresses [listWebDav] builds on it.
    final path = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    return path.isEmpty ? root : root.replace(pathSegments: [...path, '']);
  } on FormatException {
    return null;
  }
}

/// The server answered, but not with a folder.
class WebDavException implements Exception {
  const WebDavException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WebDavEntry {
  const WebDavEntry({
    required this.url,
    required this.name,
    required this.isFolder,
  });

  final Uri url;
  final String name;
  final bool isFolder;
}

/// What lies directly in [folder] (an address ending in a slash). Throws a
/// [WebDavException] when the server refuses, and the usual IO exceptions
/// when it cannot be reached.
Future<List<WebDavEntry>> listWebDav(
  HttpClient client,
  Uri folder, {
  Map<String, String>? headers,
}) async {
  const patience = Duration(seconds: 30);
  final body = utf8.encode(
    '<?xml version="1.0" encoding="utf-8"?>'
    '<D:propfind xmlns:D="DAV:"><D:prop><D:resourcetype/></D:prop>'
    '</D:propfind>',
  );
  final request = await client.openUrl('PROPFIND', folder).timeout(patience);
  headers?.forEach(request.headers.set);
  request.headers
    ..set('Depth', '1')
    ..contentType = ContentType('application', 'xml', charset: 'utf-8');
  request
    ..contentLength = body.length
    ..add(body);
  final response = await request.close().timeout(patience);
  final code = response.statusCode;
  if (code != HttpStatus.multiStatus) {
    await response.drain<void>().timeout(patience);
    throw WebDavException(switch (code) {
      HttpStatus.unauthorized ||
      HttpStatus.forbidden => 'The server refused this login (HTTP $code).',
      HttpStatus.notFound => 'The server has no such folder (HTTP $code).',
      _ => 'This address is not a WebDAV folder (HTTP $code).',
    });
  }
  final text = await utf8.decodeStream(response).timeout(patience);
  final parent = folder.pathSegments.where((s) => s.isNotEmpty).toList();
  final entries = <WebDavEntry>[];
  for (final item in XmlDocument.parse(
    text,
  ).findAllElements('response', namespaceUri: 'DAV:')) {
    final href = item.getElement('href', namespaceUri: 'DAV:')?.innerText;
    if (href == null) continue;
    final List<String> path;
    try {
      path = Uri.parse(href.trim()).pathSegments
          .where((s) => s.isNotEmpty)
          .toList();
    } on FormatException {
      continue; // a name that is not UTF-8 cannot be asked for again
    }
    // The folder itself is in the answer too; its contents are one deeper.
    if (path.length != parent.length + 1) continue;
    final isFolder = item
        .findAllElements('collection', namespaceUri: 'DAV:')
        .isNotEmpty;
    entries.add(
      WebDavEntry(
        // Built on [folder], so the login never follows a foreign address.
        url: folder.replace(
          pathSegments: [...parent, path.last, if (isFolder) ''],
        ),
        name: path.last,
        isFolder: isFolder,
      ),
    );
  }
  return entries;
}
