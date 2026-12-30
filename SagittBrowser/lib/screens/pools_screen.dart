import 'dart:async';

import 'package:flutter/material.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import '../api/booru_client.dart';
import '../data/content_block.dart';
import '../data/library_store.dart';
import '../models/booru_source.dart';
import 'shell_navigation.dart';

/// Pools of a source (Danbooru-type sites): search by name, open one to page
/// through its posts in order inside the shell.
class PoolsScreen extends StatefulWidget {
  const PoolsScreen({super.key, required this.source});

  final BooruSource source;

  static Route<void> route(BooruSource source) =>
      sagittarixFadeRoute(PoolsScreen(source: source));

  @override
  State<PoolsScreen> createState() => _PoolsScreenState();
}

class _PoolsScreenState extends State<PoolsScreen> {
  final _query = TextEditingController();
  final List<BooruPool> _pools = [];
  int _page = 0;
  bool _loading = false;
  bool _end = false;
  String? _error;
  int _gen = 0;
  CancelToken? _cancel;
  Timer? _debounce;

  late final BooruClient _client = LibraryScope.read(context)
      .clientFor(widget.source);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restart());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cancel?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _restart() {
    _cancel?.cancel();
    setState(() {
      _gen++;
      _pools.clear();
      _page = 0;
      _end = false;
      _error = null;
      _loading = false;
    });
    _more();
  }

  Future<void> _more() async {
    if (_loading || _end) return;
    final gen = _gen;
    final cancel = _cancel = CancelToken();
    setState(() => _loading = true);
    try {
      final found = await _client.pools(
        name: _query.text,
        page: _page + 1,
        cancel: cancel,
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _page++;
        _end = found.isEmpty;
        _pools.addAll([
          for (final p in found)
            if (!isHardBlockedTag(p.name.replaceAll(' ', '_'))) p,
        ]);
      });
    } on BooruException catch (e) {
      if (e.cancelled || !mounted || gen != _gen) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  void _open(BooruPool pool) {
    ShellNavigation.of(context)
        .openSearch(_client.poolQuery(pool), sourceId: widget.source.id);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: SagittarixColors.bg,
      appBar: AppBar(title: Text('Pools · ${widget.source.name}')),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) _more();
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          itemCount: _pools.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _query,
                  decoration: const InputDecoration(
                    hintText: 'Pool name, e.g. sissy training',
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 500),
                      _restart,
                    );
                  },
                  onSubmitted: (_) => _restart(),
                ),
              );
            }
            if (i == _pools.length + 1) {
              if (_error != null) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, style: t.bodySmall),
                );
              }
              if (_loading) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (_pools.isEmpty && _end) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('No pools found.', style: t.bodySmall),
                );
              }
              return const SizedBox(height: 24);
            }
            final pool = _pools[i - 1];
            return ListTile(
              leading: Icon(
                pool.isSeries
                    ? Icons.menu_book_outlined
                    : Icons.collections_outlined,
              ),
              title: Text(pool.name),
              subtitle: Text(
                '${pool.postCount} posts · '
                '${pool.isSeries ? 'series' : 'collection'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(pool),
            );
          },
        ),
      ),
    );
  }
}
