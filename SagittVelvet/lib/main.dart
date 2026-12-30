import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import 'app/scope.dart';
import 'app/velvet_theme.dart';
import 'data/api_repository.dart';
import 'data/demo_repository.dart';
import 'data/filter_storage.dart';
import 'data/profile_links.dart';
import 'data/velvet_repository.dart';
import 'screens/app_shell.dart';
import 'screens/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initSagittarixWindow();
  const storage = FilterStorage();
  const links = SagittarixProfileLinkBridge();
  // --dart-define=VELVET_API=/api (web behind nginx) or an absolute URL;
  // without it the app runs the demo.
  const api = String.fromEnvironment('VELVET_API');
  runApp(
    SagittVelvetApp(
      repository: api.isNotEmpty
          ? await ApiRepository.open(
              Uri.base.resolve(api).toString(),
              savedFilters: await storage.load(),
              persistFilters: storage.save,
            )
          : DemoRepository(
        savedFilters: await storage.load(),
        persistFilters: storage.save,
        linkBridge: links,
        links: await links.loadLinks(),
      ),
    ),
  );
  styleSagittarixWindow();
}

class SagittVelvetApp extends StatefulWidget {
  const SagittVelvetApp({super.key, required this.repository});

  final VelvetRepository repository;

  @override
  State<SagittVelvetApp> createState() => _SagittVelvetAppState();
}

class _SagittVelvetAppState extends State<SagittVelvetApp> {
  late final _shell = ShellController(widget.repository);
  late final _theme = buildVelvetTheme();

  @override
  void dispose() {
    _shell.dispose();
    widget.repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VelvetScope(
    repository: widget.repository,
    child: ShellScope(
      controller: _shell,
      child: ListenableBuilder(
        listenable: widget.repository,
        builder: (context, _) => MaterialApp(
          title: 'Sagitt.Velvet',
          debugShowCheckedModeBanner: false,
          theme: _theme,
          builder: (context, child) {
            sagittarixMotion =
                widget.repository.settings.animations &&
                !MediaQuery.of(context).disableAnimations;
            return child!;
          },
          home: const _SessionGate(),
        ),
      ),
    ),
  );
}

class _SessionGate extends StatelessWidget {
  const _SessionGate();

  @override
  Widget build(BuildContext context) =>
      context.repo.signedIn ? const AppShell() : const WelcomeScreen();
}
