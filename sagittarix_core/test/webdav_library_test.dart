import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/library.dart';
import 'package:sagittarix_core/src/library/webdav.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Kept apart from library_test.dart: testWidgets there replaces HttpClient
// with a fake, and these tests talk to a real local server.

String _entry(String href, {bool folder = false}) =>
    '<d:response><d:href>$href</d:href><d:propstat><d:prop><d:resourcetype>'
    '${folder ? '<d:collection/>' : ''}'
    '</d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status>'
    '</d:propstat></d:response>';

/// A WebDAV server for user "pup" with password "zażółć". Lists itself in
/// every answer, as real servers do.
Future<(HttpServer, String)> _server(Map<String, List<String>> folders) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final login = 'Basic ${base64Encode(utf8.encode('pup:zażółć'))}';
  server.listen((request) async {
    final response = request.response;
    final entries = folders[request.uri.path];
    if (request.headers.value('authorization') != login) {
      response.statusCode = HttpStatus.unauthorized;
    } else if (request.method != 'PROPFIND' ||
        request.headers.value('depth') != '1') {
      response.statusCode = HttpStatus.methodNotAllowed;
    } else if (entries == null) {
      response.statusCode = HttpStatus.forbidden;
    } else {
      response
        ..statusCode = HttpStatus.multiStatus
        ..headers.contentType = ContentType('application', 'xml')
        ..add(
          utf8.encode(
            '<?xml version="1.0" encoding="utf-8"?>'
            '<d:multistatus xmlns:d="DAV:">'
            '${_entry(request.uri.path, folder: true)}${entries.join()}'
            '</d:multistatus>',
          ),
        );
    }
    await response.close();
  });
  addTearDown(() => server.close(force: true));
  return (server, 'http://127.0.0.1:${server.port}/media/');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a WebDAV source finds media in every folder it can read', () async {
    final (server, base) = await _server({
      '/media/': [
        _entry('/media/a.mp4'),
        _entry('/media/notes.txt'),
        _entry('/media/Lato%20%28x%29/', folder: true),
        _entry('/media/closed/', folder: true),
      ],
      '/media/Lato%20(x)/': [
        // Absolute address, as some servers answer, with an escaped "&".
        _entry('http://internal/media/Lato%20%28x%29/ja%20&amp;%20ty.JPG'),
      ],
    });
    await setWebDavLogin(base, webDavAuth('pup', 'zażółć'));

    final items = await loadLibrary([base], rescan: true);

    expect(
      {for (final item in items) item.name: item.isVideo},
      {'a.mp4': true, 'ja & ty.JPG': false},
    );
    for (final item in items) {
      // Paths reach favourites, backups and the Dom: no login in them.
      expect(item.path, startsWith(base));
      expect(item.path, isNot(contains('pup')));
      expect(webDavHeaders(item.path), isNotNull);
    }
    expect(webDavHeaders('http://127.0.0.1:${server.port}/other/a.mp4'), null);
    expect(webDavHeaders('http://example.com/media/a.mp4'), null);
  });

  test('a refused login is reported and leaves the Library working', () async {
    final (_, base) = await _server({'/media/': []});
    await setWebDavLogin(base, webDavAuth('pup', 'wrong'));

    expect(await loadLibrary([base], rescan: true), isEmpty);

    final client = HttpClient();
    addTearDown(client.close);
    expect(
      listWebDav(client, Uri.parse(base), headers: webDavHeaders(base)),
      throwsA(
        isA<WebDavException>().having((e) => '$e', 'text', contains('401')),
      ),
    );
  });

  test('logins survive a restart and go away with their source', () async {
    const base = 'https://nas.local/media/';
    await setWebDavLogin(base, webDavAuth('pup', 'secret'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(webDavLoginsKey), contains(base));

    await setWebDavLogin(base, null);
    expect(webDavHeaders('${base}a.mp4'), null);
    expect(prefs.getString(webDavLoginsKey), isNot(contains(base)));
  });

  test('addresses are cleaned up, and need http or https', () {
    expect(
      webDavBase(' https://pup:secret@nas.local:5006/My films?x=1 '),
      Uri.parse('https://nas.local:5006/My%20films/'),
    );
    expect(webDavBase('http://nas.local'), Uri.parse('http://nas.local/'));
    // Written like the addresses of its files, which must start with it.
    expect('${webDavBase('http://nas/a%28b%29')}', 'http://nas/a(b)/');
    expect(webDavBase('nas.local/films'), null);
    expect(webDavBase(r'\\nas\films'), null);
    expect(webDavBase('https://'), null);
  });
}
