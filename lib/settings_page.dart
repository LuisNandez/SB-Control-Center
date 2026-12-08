// Es puramente UI. Es la pantalla de ajustes donde el usuario configura las rutas del juego, 7-Zip, su API Key de Nexus,
// el idioma, la apariencia (tema y diseño) y desinstala componentes core (UE4SS/CNS). Diseño de escritorio al estilo Ajustes del Sistema de macOS:
// barra lateral con categorías a la izquierda y panel de contenido a la derecha que ocupa todo el espacio.
import 'package:flutter/material.dart';
import 'l10n/app_localizations.dart';
import 'l10n/nexus_oauth_strings.dart';
import 'l10n/cns_native_strings.dart';
import 'models/installation_models.dart';
import 'notification_service.dart';
import 'services/nexus_auth.dart';
import 'package:hugeicons/hugeicons.dart';
import 'ui/theme/ios_theme.dart';
import 'ui/theme/app_themes.dart';
import 'ui/theme/app_layout.dart';
import 'ui/widgets/layout_picker.dart';
import 'ui/widgets/theme_picker.dart';
import 'ui/widgets/ios_widgets.dart';
import 'ui/widgets/ios_settings_widgets.dart';
import 'ui/widgets/gpu_acceleration_settings.dart';
import 'ui/dialogs/settings_dialogs.dart';
import 'ui/widgets/self_endorse_section.dart';
import 'ui/theme/app_metrics.dart';
import 'ui/widgets/app_title_bar.dart';
import 'ui/widgets/window_chrome_settings.dart';
import 'ui/widgets/ui_scale_settings.dart';

class SettingsPage extends StatefulWidget {
  final String? initialGameRootPath;
  final String? initialApiKey;
  final Map<String, String> skippedVersions;

  // Gestión de UE4SS y CNS
  final bool isUe4ssInstalled;
  final bool isCnsCoreInstalled;
  final Future<bool> Function() onUninstallUE4SS;
  final Future<bool> Function() onUninstallCNS;
  final VoidCallback onDeleteAllNexusInfo;
  final VoidCallback onExtractModIds;
  final VoidCallback onTestSelfUpdate;

  /// Busca una versión nueva de la app en GitHub (con aviso manual).
  final Future<void> Function() onCheckAppUpdate;

  /// Abre el historial de versiones (changelog).
  final Future<void> Function() onShowChangelog;

  /// Versión de la app que se eligió omitir (null si no hay) y cómo deshacerlo.
  final Future<String?> Function() onGetSkippedAppVersion;
  final Future<void> Function() onClearSkippedAppVersion;
  final bool isDeveloperModeEnabled;

  final Future<String?> Function() onSelectGamePath;
  final Future<String?> Function() onShowApiKeyDialog;
  final Future<void> Function() onManageSkippedVersions;
  final VoidCallback onShowLanguageDialog;
  final VoidCallback onShowAboutDialog;
  final Future<void> Function() onRefreshMetadata;
  final VoidCallback onRunSelfHealing;
  final Future<void> Function() onRepairGameStartup;
  final bool initialShowModTypeTags;
  final ValueChanged<bool> onShowModTypeTagsChanged;
  final bool initialAutoAssignOutfits;
  final ValueChanged<bool> onAutoAssignOutfitsChanged;

  /// Tema de colores actual y callback para cambiarlo (se aplica al instante).
  final AppThemeId initialThemeId;
  final ValueChanged<AppThemeId> onThemeChanged;

  /// Diseño actual (Cristal / Material / Plano) y callback para cambiarlo (al instante).
  final AppLayoutId initialLayoutId;
  final ValueChanged<AppLayoutId> onLayoutChanged;
  final VoidCallback onRunConflictPatcher;
  final VoidCallback onRevertConflictPatches;

  /// Versión del CNS instalado y actualización ya detectada (si la hay).
  final String? cnsVersion;
  final Map<String, dynamic>? cnsUpdateInfo;

  /// false si el CNS instalado no tiene un método de desinstalación que le
  /// corresponda: entonces no se muestra el botón Desinstalar.
  final bool canUninstallCns;

  /// Busca solo la actualización del CNS / abre su descarga.
  final Future<CnsUpdateCheck> Function()? onCheckCnsUpdate;
  final Future<void> Function(Map<String, dynamic> info)? onOpenCnsUpdate;

  /// Si es true, la página abre directamente "Conectividad y actualizaciones" y
  /// muestra el diálogo de la API key (lo usa el aviso inicial de la app).
  final bool startOnApiKey;

  const SettingsPage({
    super.key,
    required this.initialGameRootPath,
    required this.initialApiKey,
    required this.skippedVersions,
    required this.isUe4ssInstalled,
    required this.isCnsCoreInstalled,
    required this.onUninstallUE4SS,
    required this.onUninstallCNS,
    required this.onDeleteAllNexusInfo,
    required this.onExtractModIds,
    required this.onTestSelfUpdate,
    required this.onCheckAppUpdate,
    required this.onShowChangelog,
    required this.onGetSkippedAppVersion,
    required this.onClearSkippedAppVersion,
    required this.isDeveloperModeEnabled,
    required this.onSelectGamePath,
    required this.onShowApiKeyDialog,
    required this.onManageSkippedVersions,
    required this.onShowLanguageDialog,
    required this.onShowAboutDialog,
    required this.onRefreshMetadata,
    required this.onRunSelfHealing,
    required this.onRepairGameStartup,
    required this.initialShowModTypeTags,
    required this.onShowModTypeTagsChanged,
    required this.initialAutoAssignOutfits,
    required this.onAutoAssignOutfitsChanged,
    required this.initialThemeId,
    required this.onThemeChanged,
    required this.initialLayoutId,
    required this.onLayoutChanged,
    required this.onRunConflictPatcher,
    required this.onRevertConflictPatches,
    this.startOnApiKey = false,
    this.cnsVersion,
    this.cnsUpdateInfo,
    this.canUninstallCns = true,
    this.onCheckCnsUpdate,
    this.onOpenCnsUpdate,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

enum _Pane { general, appearance, paths, core, connectivity, developer }

class _SettingsPageState extends State<SettingsPage> {
  late String? gameRootPath;
  late String? apiKey;

  late bool isUe4ssInstalled;
  late bool isCnsCoreInstalled;
  late bool _showModTypeTags;
  late bool _autoAssignOutfits;
  late AppThemeId _themeId;
  late AppLayoutId _layoutId;

  _Pane _selected = _Pane.general;
  bool _refreshingMetadata = false;
  bool _checkingAppUpdate = false;
  String? _skippedAppVersion;
  bool _signingIn = false;

  String? _cnsVersion;
  Map<String, dynamic>? _cnsUpdate;
  bool _checkingCnsUpdate = false;
  CnsUpdateStatus? _cnsCheckStatus;

  @override
  void initState() {
    super.initState();
    NexusAuth.sessionListenable.addListener(_onNexusSessionChanged);
    gameRootPath = widget.initialGameRootPath;
    apiKey = widget.initialApiKey;
    isUe4ssInstalled = widget.isUe4ssInstalled;
    isCnsCoreInstalled = widget.isCnsCoreInstalled;
    _cnsVersion = widget.cnsVersion;
    _cnsUpdate = widget.cnsUpdateInfo;
    _showModTypeTags = widget.initialShowModTypeTags;
    _autoAssignOutfits = widget.initialAutoAssignOutfits;
    _themeId = widget.initialThemeId;
    _layoutId = widget.initialLayoutId;
    _loadSkippedAppVersion();
    if (widget.startOnApiKey) {
      _selected = _Pane.connectivity;
      // Tras el primer frame (con la página ya construida) se abre el diálogo.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editApiKey();
      });
    }
  }

  @override
  void dispose() {
    NexusAuth.sessionListenable.removeListener(_onNexusSessionChanged);
    // Si se sale de Ajustes mientras se espera al navegador, se cierra el puerto local.
    if (_signingIn) NexusOAuthService.cancelSignIn();
    super.dispose();
  }

  void _onNexusSessionChanged() {
    if (mounted) setState(() {});
  }

  /// Toque en la fila "Iniciar sesión con Nexus Mods": inicia, cancela la
  /// espera o (con sesión) cierra la sesión.
  Future<void> _onNexusTileTap() async {
    final t = NexusOAuthStrings.of(context);

    if (_signingIn) {
      NexusOAuthService.cancelSignIn();
      return;
    }

    if (NexusAuth.isSignedIn) {
      final ok = await SettingsDialogs.confirm(
        context: context,
        title: t.signOutTitle,
        message: t.signOutMessage,
        confirmLabel: t.signOutAction,
        destructive: true,
      );
      if (!ok || !mounted) return;
      await NexusOAuthService.signOut();
      if (mounted) {
        NotificationService.instance.show(
          context: context,
          type: NotificationType.info,
          title: t.signedOut,
        );
      }
      return;
    }

    setState(() => _signingIn = true);
    final result = await NexusOAuthService.signIn();
    if (!mounted) return;
    setState(() => _signingIn = false);

    String? message;
    var type = NotificationType.error;
    switch (result) {
      case NexusSignInResult.success:
        message = t.signedInOk;
        type = NotificationType.success;
        break;
      case NexusSignInResult.cancelled:
        message = t.cancelled;
        type = NotificationType.info;
        break;
      case NexusSignInResult.portBusy:
        message = t.portBusy.replaceAll('{port}', '${NexusOAuthConfig.redirectPort}');
        break;
      case NexusSignInResult.denied:
        message = t.denied;
        break;
      case NexusSignInResult.timeout:
        message = t.timeout;
        break;
      case NexusSignInResult.browserFailed:
        message = t.browserFailed;
        break;
      case NexusSignInResult.failed:
        message = t.failed;
        break;
      case NexusSignInResult.notConfigured:
      case NexusSignInResult.alreadyInProgress:
        break;
    }
    if (message != null) {
      NotificationService.instance.show(context: context, type: type, title: message);
    }
  }

  /// Fila de inicio de sesión OAuth (recomendado) junto a la API key manual.
  Widget _nexusSignInTile() {
    final t = NexusOAuthStrings.of(context);
    final signedIn = NexusAuth.isSignedIn;
    final configured = NexusOAuthConfig.isConfigured;

    String subtitle;
    Color color;
    if (signedIn) {
      final name = NexusAuth.userName;
      subtitle = name == null || name.isEmpty
          ? t.signedInGeneric
          : t.signedInAs.replaceAll('{name}', name);
      color = IosColors.green;
    } else if (_signingIn) {
      subtitle = '${t.waiting} ${t.waitingTapToCancel}';
      color = IosColors.orange;
    } else if (!configured) {
      subtitle = t.notConfigured;
      color = IosColors.orange;
    } else {
      subtitle = t.signInSubtitle;
      color = IosColors.orange;
    }

    return IosSettingsTile(
      leading: IosIconBadge(
        color: IosColors.green,
        child: const Icon(Icons.login_rounded, color: Colors.white, size: 16),
      ),
      title: t.signInTitle,
      subtitle: subtitle,
      subtitleColor: color,
      trailing: _signingIn
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      showChevron: !_signingIn && (configured || signedIn),
      onTap: (configured || signedIn) ? _onNexusTileTap : null,
    );
  }

  /// Lee la versión de la app omitida (para mostrar la opción de deshacerlo).
  Future<void> _loadSkippedAppVersion() async {
    final v = await widget.onGetSkippedAppVersion();
    if (mounted) setState(() => _skippedAppVersion = v);
  }

  /// Abre el diálogo de la API key y refleja el resultado en la página.
  Future<void> _editApiKey() async {
    final newKey = await widget.onShowApiKeyDialog();
    if (newKey != null && mounted) {
      setState(() => apiKey = newKey);
    }
  }

  /// Icono blanco para dentro de una insignia de color.
  Widget _badgeIcon(dynamic icon) =>
      HugeIcon(icon: icon, color: Colors.white, size: 16.0);

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final panes = <_PaneInfo>[
      _PaneInfo(
        pane: _Pane.general,
        label: l10n.settingsGeneral,
        color: IosColors.gray,
        icon: (s) => HugeIcon(
          icon: HugeIcons.strokeRoundedSetting07,
          color: Colors.white,
          size: s,
        ),
      ),
      _PaneInfo(
        pane: _Pane.appearance,
        label: l10n.settingsAppearance,
        color: IosColors.teal,
        icon: (s) => Icon(Icons.palette_rounded, color: Colors.white, size: s),
      ),
      _PaneInfo(
        pane: _Pane.paths,
        label: l10n.settingsPathsAndTools,
        color: IosColors.blue,
        icon: (s) => HugeIcon(
          icon: HugeIcons.strokeRoundedFolder02,
          color: Colors.white,
          size: s,
        ),
      ),
      _PaneInfo(
        pane: _Pane.core,
        label: l10n.settingsCoreComponents,
        color: IosColors.purple,
        icon: (s) => HugeIcon(
          icon: HugeIcons.strokeRoundedChip,
          color: Colors.white,
          size: s,
        ),
      ),
      _PaneInfo(
        pane: _Pane.connectivity,
        label: l10n.settingsConnectivity,
        color: IosColors.green,
        icon: (s) => HugeIcon(
          icon: HugeIcons.strokeRoundedWifiSync,
          color: Colors.white,
          size: s,
        ),
      ),
      if (widget.isDeveloperModeEnabled)
        _PaneInfo(
          pane: _Pane.developer,
          label: l10n.settingsDeveloperOptions,
          color: IosColors.orange,
          icon: (s) => Icon(Icons.code_rounded, color: Colors.white, size: s),
        ),
    ];

    // Si el modo desarrollador se desactivara con el panel abierto, volvemos a General.
    final current = panes.firstWhere(
      (p) => p.pane == _selected,
      orElse: () => panes.first,
    );

    return Scaffold(
      backgroundColor: IosColors.background,
      body: Row(
        children: [
          _buildSidebar(l10n, panes, current),
          Container(width: 0.5, color: IosColors.separator),
          Expanded(child: _buildContentPane(l10n, current)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- sidebar

  Widget _buildSidebar(
    AppLocalizations l10n,
    List<_PaneInfo> panes,
    _PaneInfo current,
  ) {
    return Container(
      width: 232,
      color: IosColors.bar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Volver a la ventana principal. Con la barra fusionada es también
          // la zona de arrastre y deja sitio al semáforo (si va a la izquierda).
          WindowChrome.dragArea(
            Padding(
              padding: EdgeInsets.fromLTRB(
                12 + WindowChrome.leftInset,
                WindowChrome.merged.value
                    ? (WindowChrome.barHeight - 34) / 2
                    : 12,
                12,
                WindowChrome.merged.value
                    ? (WindowChrome.barHeight - 34) / 2
                    : 0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IosToolbarButton(
                  width: 34,
                  height: 34,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 16,
                    color: IosColors.blue,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 14),
            child: Text(
              l10n.settings,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: IosColors.label,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
              children: [
                for (final p in panes)
                  _SidebarItem(
                    label: p.label,
                    color: p.color,
                    icon: p.icon,
                    selected: p.pane == current.pane,
                    onTap: () => setState(() => _selected = p.pane),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ content pane

  Widget _buildContentPane(AppLocalizations l10n, _PaneInfo current) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra de título del panel (como la de Ajustes del Sistema)
        WindowChrome.dragArea(
          Container(
            // Fusionada: misma altura que la barra de herramientas principal.
            height: WindowChrome.merged.value ? WindowChrome.barHeight : 56,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 28),
            decoration: BoxDecoration(
              color: IosColors.background,
              border: Border(
                bottom: BorderSide(color: IosColors.separator, width: 0.5),
              ),
            ),
            child: Text(
              current.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: IosColors.label,
              ),
            ),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 140),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            child: ListView(
              key: ValueKey(current.pane),
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
              children: _paneSections(l10n, current.pane),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _paneSections(AppLocalizations l10n, _Pane pane) {
    switch (pane) {
      case _Pane.general:
        return _generalSections(l10n);
      case _Pane.appearance:
        return _appearanceSections(l10n);
      case _Pane.paths:
        return _pathsSections(l10n);
      case _Pane.core:
        return _coreSections(l10n);
      case _Pane.connectivity:
        return _connectivitySections(l10n);
      case _Pane.developer:
        return _developerSections(l10n);
    }
  }

  // ---------------------------------------------------------------- General

  List<Widget> _generalSections(AppLocalizations l10n) {
    final String langCode = Localizations.localeOf(context).languageCode;
    return [
      IosSettingsSection(
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.blue,
              child: _badgeIcon(HugeIcons.strokeRoundedLanguageSquare),
            ),
            title: l10n.settingsLanguage,
            subtitle: l10n.settingsLanguageDesc,
            value:
                SettingsDialogs.languages[langCode] ?? langCode.toUpperCase(),
            showChevron: true,
            onTap: widget.onShowLanguageDialog,
          ),
          IosSettingsSwitchTile(
            leading: IosIconBadge(
              color: IosColors.orange,
              child: _badgeIcon(HugeIcons.strokeRoundedLabel),
            ),
            title: l10n.settingsShowModTagsTitle,
            subtitle: l10n.settingsShowModTagsDesc,
            value: _showModTypeTags,
            onChanged: (bool newValue) {
              setState(() => _showModTypeTags = newValue);
              widget.onShowModTypeTagsChanged(newValue);
            },
          ),
          IosSettingsSwitchTile(
            leading: IosIconBadge(
              color: IosColors.purple,
              child: _badgeIcon(HugeIcons.strokeRoundedHanger),
            ),
            title: l10n.settingsAutoOutfit,
            subtitle: l10n.settingsAutoOutfitDesc,
            value: _autoAssignOutfits,
            onChanged: (bool newValue) {
              setState(() => _autoAssignOutfits = newValue);
              widget.onAutoAssignOutfitsChanged(newValue);
            },
          ),
        ],
      ),
      // Rendimiento: usar la gráfica de alto rendimiento de Windows (opt-in).
      const GpuAccelerationSection(),
      // Acerca de (vive dentro de General)
      IosSettingsSection(
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.gray,
              child: _badgeIcon(HugeIcons.strokeRoundedAlertSquare),
            ),
            title: l10n.settingsAbout,
            subtitle: l10n.settingsAboutDesc,
            showChevron: true,
            onTap: widget.onShowAboutDialog,
          ),
        ],
      ),
      // Endorse de la propia app (solo aparece si la cuenta aún no la endorsó)
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: SelfEndorseSection(),
      ),
    ];
  }

  // -------------------------------------------------------------- Apariencia

  /// Tema de colores + diseño de la interfaz. Ambos se aplican al instante en
  /// toda la app y son independientes: cualquier tema funciona con cualquier
  /// diseño.
  List<Widget> _appearanceSections(AppLocalizations l10n) {
    return [
      IosSettingsSection(
        title: l10n.settingsTheme,
        footer: l10n.settingsThemeDesc,
        children: [
          IosThemePicker(
            selected: _themeId,
            onChanged: (AppThemeId id) {
              if (id == _themeId) return;
              setState(() => _themeId = id);
              widget.onThemeChanged(id);
            },
          ),
        ],
      ),
      IosSettingsSection(
        title: l10n.settingsLayout,
        footer: l10n.settingsLayoutDesc,
        children: [
          IosLayoutPicker(
            selected: _layoutId,
            onChanged: (AppLayoutId id) {
              if (id == _layoutId) return;
              setState(() => _layoutId = id);
              widget.onLayoutChanged(id);
            },
          ),
        ],
      ),
      // Tamaño de letra y de las tarjetas.
      ...uiScaleSections(context),
      // Botones de la ventana y barra fusionada.
      ...windowChromeSections(context),
    ];
  }

  // ---------------------------------------------------- Rutas y herramientas

  List<Widget> _pathsSections(AppLocalizations l10n) {
    return [
      IosSettingsSection(
        title: l10n.settingsGroupPaths,
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.blue,
              child: _badgeIcon(HugeIcons.strokeRoundedFolder02),
            ),
            title: l10n.settingsGameFolder,
            subtitle: gameRootPath ?? l10n.settingsApiKeyNotSet,
            subtitleColor: gameRootPath == null ? IosColors.orange : null,
            showChevron: true,
            onTap: () async {
              final newPath = await widget.onSelectGamePath();
              if (newPath != null) {
                setState(() => gameRootPath = newPath);
              }
            },
          ),
        ],
      ),
      IosSettingsSection(
        title: l10n.settingsGroupTools,
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.green,
              child: _badgeIcon(HugeIcons.strokeRoundedRepair),
            ),
            title: l10n.settingsRepairMods,
            subtitle: l10n.settingsRepairModsDesc,
            showChevron: true,
            onTap: widget.onRunSelfHealing,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.orange,
              child: _badgeIcon(HugeIcons.strokeRoundedRepair),
            ),
            title: l10n.runConflictPatcherTitle,
            subtitle: l10n.runConflictPatcherSubtitlePython,
            showChevron: true,
            onTap: widget.onRunConflictPatcher,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.gray,
              child: Icon(
                Icons.settings_backup_restore_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: l10n.revertPatchesTitle,
            subtitle: l10n.revertPatchesDesc,
            showChevron: true,
            onTap: widget.onRevertConflictPatches,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.red,
              child: Icon(
                Icons.videogame_asset_off_outlined,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: l10n.settingsFixGameStartup,
            subtitle: l10n.settingsFixGameStartupDesc,
            showChevron: true,
            onTap: widget.onRepairGameStartup,
          ),
        ],
      ),
    ];
  }

  // ------------------------------------------------- Componentes principales

  List<Widget> _coreSections(AppLocalizations l10n) {
    return [
      IosSettingsSection(
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.purple,
              child: Icon(
                Icons.shape_line_outlined,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: 'UE4SS',
            subtitle: isUe4ssInstalled
                ? l10n.installedStatus
                : l10n.notInstalledStatus,
            subtitleColor: isUe4ssInstalled
                ? IosColors.green
                : IosColors.secondaryLabel,
            trailing: isUe4ssInstalled
                ? IosTextButton(
                    label: l10n.uninstallButton,
                    color: IosColors.red,
                    onPressed: () async {
                      final success = await widget.onUninstallUE4SS();
                      if (success && mounted) {
                        setState(() => isUe4ssInstalled = false);
                      }
                    },
                  )
                : null,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.teal,
              child: _badgeIcon(HugeIcons.strokeRoundedChip),
            ),
            title: l10n.cnsCoreSystem,
            subtitle: isCnsCoreInstalled
                ? (_cnsVersion != null
                    ? '${l10n.installedStatus} · ${CnsNativeStrings.of(context).versionLabel.replaceAll('{version}', _cnsVersion!.replaceFirst(RegExp(r'^[vV]'), ''))}'
                    : l10n.installedStatus)
                : l10n.notInstalledStatus,
            subtitleColor: isCnsCoreInstalled
                ? IosColors.green
                : IosColors.secondaryLabel,
            trailing: isCnsCoreInstalled && widget.canUninstallCns
                ? IosTextButton(
                    label: l10n.uninstallButton,
                    color: IosColors.red,
                    onPressed: () async {
                      final success = await widget.onUninstallCNS();
                      if (success && mounted) {
                        setState(() {
                          isCnsCoreInstalled = false;
                          _cnsUpdate = null;
                          _cnsCheckStatus = null;
                        });
                      }
                    },
                  )
                : null,
          ),
          if (isCnsCoreInstalled && !widget.canUninstallCns)
            IosSettingsTile(
              leading: IosIconBadge(
                color: IosColors.orange,
                child: const Icon(Icons.info_outline, color: Colors.white, size: 16),
              ),
              title: CnsNativeStrings.of(context).uninstallUnavailable,
            ),
          if (isCnsCoreInstalled && widget.onCheckCnsUpdate != null)
            _cnsUpdateTile(l10n),
        ],
      ),
    ];
  }

  String _cnsUpdateSubtitle(AppLocalizations l10n, CnsNativeStrings s) {
    if (_checkingCnsUpdate) return s.checking;
    if (_cnsUpdate != null) {
      return '${l10n.updateAvailable(_cnsUpdate!['version'].toString().replaceFirst(RegExp(r'^[vV]'), ''))} · ${s.tapToDownload}';
    }
    switch (_cnsCheckStatus) {
      case CnsUpdateStatus.upToDate:
        return s.upToDate;
      case CnsUpdateStatus.noApiKey:
        return s.needsApiKey;
      case CnsUpdateStatus.error:
        return s.checkFailed;
      default:
        return s.checkUpdateTitle;
    }
  }

  Future<void> _onCnsUpdateTap() async {
    final info = _cnsUpdate;
    if (info != null && widget.onOpenCnsUpdate != null) {
      await widget.onOpenCnsUpdate!(info);
      return;
    }
    setState(() => _checkingCnsUpdate = true);
    try {
      final r = await widget.onCheckCnsUpdate!();
      if (!mounted) return;
      setState(() {
        _cnsCheckStatus = r.status;
        _cnsUpdate =
            r.status == CnsUpdateStatus.updateAvailable ? r.info : null;
        if (r.version != null) _cnsVersion = r.version;
      });
    } catch (_) {
      if (mounted) setState(() => _cnsCheckStatus = CnsUpdateStatus.error);
    } finally {
      if (mounted) setState(() => _checkingCnsUpdate = false);
    }
  }

  Widget _cnsUpdateTile(AppLocalizations l10n) {
    final s = CnsNativeStrings.of(context);
    final hasUpdate = _cnsUpdate != null;
    return IosSettingsTile(
      leading: IosIconBadge(
        color: hasUpdate ? IosColors.yellow : IosColors.blue,
        child: _badgeIcon(HugeIcons.strokeRoundedArchiveArrowDown),
      ),
      title: s.checkUpdateTitle,
      subtitle: _cnsUpdateSubtitle(l10n, s),
      subtitleColor: hasUpdate ? IosColors.yellow : IosColors.secondaryLabel,
      trailing: _checkingCnsUpdate
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      showChevron: !_checkingCnsUpdate,
      onTap: _checkingCnsUpdate ? null : _onCnsUpdateTap,
    );
  }

  // ------------------------------------------------------------ Conectividad

  List<Widget> _connectivitySections(AppLocalizations l10n) {
    final bool isApiKeySet = apiKey != null && apiKey!.isNotEmpty;
    return [
      IosSettingsSection(
        children: [
          _nexusSignInTile(),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.yellow,
              child: _badgeIcon(HugeIcons.strokeRoundedKey01),
            ),
            title: l10n.settingsApiKey,
            subtitle: isApiKeySet
                ? l10n.settingsApiKeySet
                : l10n.settingsApiKeyNotSet,
            subtitleColor: isApiKeySet ? IosColors.green : IosColors.orange,
            showChevron: true,
            onTap: _editApiKey,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.blue,
              child: _badgeIcon(HugeIcons.strokeRoundedArchiveArrowDown),
            ),
            title: l10n.settingsCheckAppUpdate,
            subtitle: l10n.settingsCheckAppUpdateDesc,
            trailing: _checkingAppUpdate
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            showChevron: !_checkingAppUpdate,
            onTap: _checkingAppUpdate
                ? null
                : () async {
                    setState(() => _checkingAppUpdate = true);
                    try {
                      await widget.onCheckAppUpdate();
                      await _loadSkippedAppVersion();
                    } finally {
                      if (mounted) setState(() => _checkingAppUpdate = false);
                    }
                  },
          ),
          if (_skippedAppVersion != null)
            IosSettingsTile(
              leading: IosIconBadge(
                color: IosColors.orange,
                child: _badgeIcon(HugeIcons.strokeRoundedRefresh01),
              ),
              title: l10n.settingsSkippedAppVersion,
              subtitle: l10n.settingsSkippedAppVersionDesc(_skippedAppVersion!),
              showChevron: true,
              onTap: () async {
                await widget.onClearSkippedAppVersion();
                await _loadSkippedAppVersion();
              },
            ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.purple,
              child: _badgeIcon(HugeIcons.strokeRoundedBook04),
            ),
            title: l10n.settingsChangelog,
            subtitle: l10n.settingsChangelogDesc,
            showChevron: true,
            onTap: widget.onShowChangelog,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.red,
              child: _badgeIcon(HugeIcons.strokeRoundedNext),
            ),
            title: l10n.settingsSkippedVersions,
            subtitle: l10n.settingsSkippedVersionsCount(
              widget.skippedVersions.length,
            ),
            showChevron: true,
            onTap: () async {
              await widget.onManageSkippedVersions();
              if (mounted) setState(() {});
            },
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.green,
              child: _badgeIcon(HugeIcons.strokeRoundedRefresh01),
            ),
            title: l10n.settingsRefreshMetadata,
            subtitle: l10n.settingsRefreshMetadataDesc,
            trailing: _refreshingMetadata
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            showChevron: !_refreshingMetadata,
            onTap: _refreshingMetadata
                ? null
                : () async {
                    setState(() => _refreshingMetadata = true);
                    try {
                      await widget.onRefreshMetadata();
                    } finally {
                      if (mounted) setState(() => _refreshingMetadata = false);
                    }
                  },
          ),
        ],
      ),
    ];
  }

  // ------------------------------------------------- Opciones de desarrollador

  List<Widget> _developerSections(AppLocalizations l10n) {
    return [
      IosSettingsSection(
        children: [
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.orange,
              child: Icon(
                Icons.delete_sweep_outlined,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: l10n.devDeleteNexusInfoTitle,
            subtitle: l10n.devDeleteNexusInfoDesc,
            showChevron: true,
            onTap: widget.onDeleteAllNexusInfo,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.blue,
              child: Icon(
                Icons.upload_file_outlined,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: l10n.devExtractIdsTitle,
            subtitle: l10n.devExtractIdsDesc,
            showChevron: true,
            onTap: widget.onExtractModIds,
          ),
          IosSettingsTile(
            leading: IosIconBadge(
              color: IosColors.green,
              child: Icon(
                Icons.system_update_alt_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
            title: l10n.devTestSelfUpdateTitle,
            subtitle: l10n.devTestSelfUpdateDesc,
            showChevron: true,
            onTap: widget.onTestSelfUpdate,
          ),
        ],
      ),
    ];
  }
}

/// Datos de una categoría de la barra lateral.
class _PaneInfo {
  const _PaneInfo({
    required this.pane,
    required this.label,
    required this.color,
    required this.icon,
  });

  final _Pane pane;
  final String label;
  final Color color;
  final Widget Function(double size) icon;
}

/// Fila de la barra lateral: insignia de color + nombre. La categoría activa se
/// resalta con el color de acento, igual que en Ajustes del Sistema de macOS.
class _SidebarItem extends StatefulWidget {
  const _SidebarItem({
    required this.label,
    required this.color,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Widget Function(double size) icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final Color bg = widget.selected
        ? IosColors.blue
        : (_hover ? IosColors.overlay(0x14) : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: 36,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppMetrics.radius(8),
          ),
          child: Row(
            children: [
              IosIconBadge(
                color: widget.color,
                size: 24,
                child: widget.icon(15),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: widget.selected
                        ? FontWeight.w500
                        : FontWeight.w400,
                    letterSpacing: -0.15,
                    color: IosColors.label,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}